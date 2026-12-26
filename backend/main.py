import random
import secrets
from typing import Optional

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from db import get_conn, hash_password, verify_password
from game_logic import (
    PLOT_UNLOCK_BASE_COST,
    SEASONS,
    add_inventory_resource,
    add_inventory_tool,
    advance_crop_growth,
    bump_quest_progress,
    exp_to_level,
    fetch_full_state,
    get_base_id,
    get_building_level,
    get_dynamic_price,
    now_utc,
    remove_inventory_resource,
    serialize_row,
)

app = FastAPI(title="SqlFarm v2 API", version="2.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

SAFE_TABLES = {
    "Resources": "SELECT * FROM Resources ORDER BY Category, ResourceName LIMIT 100",
    "Resources_SrcReq": "SELECT * FROM Resources_SrcReq ORDER BY ResourceName LIMIT 100",
    "Buildings": "SELECT * FROM Buildings ORDER BY LevelReq, BuildingName LIMIT 100",
    "Buildings_Storage": "SELECT * FROM Buildings_Storage ORDER BY BuildingName LIMIT 100",
    "Buildings_Input": "SELECT * FROM Buildings_Input ORDER BY BuildingName LIMIT 100",
    "Buildings_Output": "SELECT * FROM Buildings_Output ORDER BY BuildingName LIMIT 100",
    "Building_Cost": "SELECT * FROM Building_Cost ORDER BY BuildingName, ResourceName LIMIT 100",
    "Building_Cost_Effort": "SELECT * FROM Building_Cost_Effort ORDER BY BuildingName LIMIT 100",
    "Player": "SELECT Player_ID, PlayerName, Coins, EXP, Pos_x, Pos_y, Water_Reserve, Current_Season, Day_Number, Updated_At FROM Player ORDER BY Player_ID LIMIT 100",
    "Base": "SELECT * FROM Base ORDER BY Base_ID LIMIT 100",
    "Plots": "SELECT * FROM Plots ORDER BY Base_ID, Pos_y, Pos_x LIMIT 100",
    "Has": "SELECT * FROM Has ORDER BY Base_ID, Pos_y, Pos_x LIMIT 100",
    "Builds": "SELECT * FROM Builds ORDER BY Player_ID, BuildingName LIMIT 100",
    "Tools": "SELECT * FROM Tools ORDER BY UnlockLevel, ToolName LIMIT 100",
    "Inventory": "SELECT * FROM Inventory ORDER BY Player_ID, SlotNumber LIMIT 100",
    "MarketPlace": "SELECT * FROM MarketPlace ORDER BY MarketName LIMIT 100",
    "FarmersShop": "SELECT * FROM FarmersShop LIMIT 100",
    "HardwareDepot": "SELECT * FROM HardwareDepot LIMIT 100",
    "GeneralStore": "SELECT * FROM GeneralStore LIMIT 100",
    "Trade": "SELECT * FROM Trade ORDER BY Tr_ID DESC LIMIT 100",
    "Harvest_History": "SELECT * FROM Harvest_History ORDER BY Harvest_ID DESC LIMIT 100",
    "Resource_Logs": "SELECT * FROM Resource_Logs ORDER BY Log_ID DESC LIMIT 100",
    "Quests": "SELECT * FROM Quests ORDER BY Quest_ID LIMIT 100",
    "Quest_Progress": "SELECT * FROM Quest_Progress ORDER BY Player_ID, Quest_ID LIMIT 100",
    "Demo_Records": "SELECT * FROM Demo_Records ORDER BY Record_ID DESC LIMIT 100",
}


# ---------- Payloads ----------

class AuthPayload(BaseModel):
    username: str = Field(min_length=2, max_length=50)
    password: str = Field(min_length=2, max_length=100)


class SavePayload(BaseModel):
    pos_x: float
    pos_y: float


class PlotCoord(BaseModel):
    pos_x: int = Field(ge=0, le=7)
    pos_y: int = Field(ge=0, le=5)


class PlantPayload(PlotCoord):
    seed_name: str


class PlaceBuildingPayload(PlotCoord):
    building_name: str


class UpgradeBuildingPayload(BaseModel):
    building_name: str


class GatherPayload(BaseModel):
    resource_name: str = Field(pattern="^(wood|stone|iron_ore|fiber)$")


class SawmillPayload(BaseModel):
    batches: int = Field(default=1, ge=1, le=20)


class MarketBuyPayload(BaseModel):
    market_name: str
    item_name: str
    item_type: str = Field(pattern="^(resource|tool)$")
    qty: int = Field(default=1, ge=1, le=99)


class MarketSellPayload(BaseModel):
    market_name: str = "GeneralStore"
    resource_name: str
    qty: int = Field(default=1, ge=1, le=99)


class CraftPayload(BaseModel):
    tool_name: str


CRAFT_RECIPES = {
    "axe_basic":          {"ingredients": {"wood": 3, "stone": 2}, "desc": "+1 wood per tree chop."},
    "pickaxe_basic":      {"ingredients": {"wood": 2, "stone": 3}, "desc": "+1 stone/ore per rock hit."},
    "watering_can_basic": {"ingredients": {"stone": 2, "iron_ore": 1}, "desc": "Spare watering can."},
    "hoe_basic":          {"ingredients": {"wood": 2, "stone": 1}, "desc": "Sturdy farming hoe."},
    "scythe_basic":       {"ingredients": {"wood": 2, "iron_ore": 2, "stone": 1}, "desc": "35% chance for 2x harvest."},
    "shovel_basic":       {"ingredients": {"planks": 2, "iron_ore": 1}, "desc": "Heavy-duty soil shovel."},
    "fishing_rod_basic":  {"ingredients": {"planks": 2, "wood": 2, "stone": 1}, "desc": "Crafted pond fishing rod."},
}


class DemoRecordPayload(BaseModel):
    title: str = Field(min_length=1, max_length=100)
    category: str = Field(default="farming", max_length=40)
    value_int: int = 0
    notes: str = Field(default="", max_length=255)


# ---------- Auth Dependency ----------

def current_player_id(authorization: Optional[str] = Header(default=None)) -> int:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing Bearer token")
    token = authorization.split(" ", 1)[1].strip()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Player_ID FROM Player_Sessions WHERE Token = %s", (token,))
            row = cur.fetchone()
            if not row:
                raise HTTPException(status_code=401, detail="Invalid or expired session")
            return int(row["Player_ID"])


# ---------- Health & Accounts ----------

@app.get("/health")
def health():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT VERSION() AS mysql_version, DATABASE() AS db_name")
            info = cur.fetchone()
    return {"status": "ok", "mysql_version": info["mysql_version"], "database": info["db_name"]}


@app.get("/players")
def list_players():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Player_ID, PlayerName, Coins, EXP, Current_Season, Day_Number FROM Player ORDER BY Player_ID")
            rows = []
            for r in cur.fetchall():
                sr = serialize_row(r)
                sr["Level"] = exp_to_level(int(r["EXP"]))
                rows.append(sr)
            return {"players": rows}


@app.post("/auth/register")
def register(payload: AuthPayload):
    username = payload.username.strip()
    pw_hash = hash_password(payload.password)
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Player_ID FROM Player WHERE PlayerName = %s", (username,))
            if cur.fetchone():
                raise HTTPException(status_code=409, detail="Username already taken")
            cur.execute(
                """
                INSERT INTO Player (PlayerName, Password, Coins, EXP, Pos_x, Pos_y, Water_Reserve, Current_Season, Day_Number)
                VALUES (%s, %s, 180, 0, 560.0, 740.0, 10, 'spring', 1)
                """,
                (username, pw_hash),
            )
            pid = int(cur.lastrowid)

            # Starter Base & 8x6 Plots (with starter House & Warehouse placed)
            get_base_id(cur, pid)
            cur.execute("INSERT INTO Builds (Player_ID, BuildingName, B_Level) VALUES (%s, 'House', 1)", (pid,))
            cur.execute("INSERT INTO Builds (Player_ID, BuildingName, B_Level) VALUES (%s, 'Warehouse', 1)", (pid,))

            # Starter Tools & Resources
            add_inventory_tool(cur, pid, "hoe_basic", 1)
            add_inventory_tool(cur, pid, "watering_can_basic", 1)
            add_inventory_resource(cur, pid, "seeds_carrot", 5, "starter")
            add_inventory_resource(cur, pid, "seeds_wheat", 4, "starter")
            add_inventory_resource(cur, pid, "wood", 6, "starter")
            add_inventory_resource(cur, pid, "stone", 6, "starter")
            add_inventory_resource(cur, pid, "fertilizer", 2, "starter")

            token = secrets.token_hex(32)
            cur.execute("INSERT INTO Player_Sessions (Token, Player_ID) VALUES (%s, %s)", (token, pid))
            state = fetch_full_state(cur, pid)
    return {"token": token, "state": state}


@app.post("/auth/login")
def login(payload: AuthPayload):
    username = payload.username.strip()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Player_ID, Password FROM Player WHERE PlayerName = %s", (username,))
            row = cur.fetchone()
            if not row or not verify_password(payload.password, row["Password"]):
                raise HTTPException(status_code=401, detail="Invalid username or password")
            pid = int(row["Player_ID"])
            token = secrets.token_hex(32)
            cur.execute("INSERT INTO Player_Sessions (Token, Player_ID) VALUES (%s, %s)", (token, pid))
            state = fetch_full_state(cur, pid)
    return {"token": token, "state": state}


@app.post("/auth/logout")
def logout(authorization: Optional[str] = Header(default=None)):
    if authorization and authorization.startswith("Bearer "):
        token = authorization.split(" ", 1)[1].strip()
        with get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("DELETE FROM Player_Sessions WHERE Token = %s", (token,))
    return {"status": "logged_out"}


@app.get("/state")
def get_state(pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            return fetch_full_state(cur, pid)


@app.post("/state/save")
def save_state(payload: SavePayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("UPDATE Player SET Pos_x = %s, Pos_y = %s WHERE Player_ID = %s", (payload.pos_x, payload.pos_y, pid))
            state = fetch_full_state(cur, pid)
    return {"message": "Saved game state to MySQL", "state": state}


@app.post("/state/next-season")
def next_season(pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Current_Season, Day_Number FROM Player WHERE Player_ID = %s", (pid,))
            row = cur.fetchone()
            idx = SEASONS.index(row["Current_Season"])
            nxt = SEASONS[(idx + 1) % len(SEASONS)]
            cur.execute(
                "UPDATE Player SET Current_Season = %s, Day_Number = Day_Number + 1 WHERE Player_ID = %s",
                (nxt, pid),
            )
            # Restock marketplace shops at the start of each new season
            cur.execute("UPDATE FarmersShop SET StockOfSeeds = LEAST(300, StockOfSeeds + 40)")
            cur.execute("UPDATE HardwareDepot SET StockOfTools = LEAST(100, StockOfTools + 10)")
            cur.execute("UPDATE GeneralStore SET StockOfSeeds = LEAST(250, StockOfSeeds + 30), StockOfTools = LEAST(80, StockOfTools + 8)")
            state = fetch_full_state(cur, pid)
    return {"message": f"Season changed to {nxt.upper()}!", "state": state}


# ---------- Person 1: Farming & Agriculture ----------

@app.post("/farm/unlock")
def unlock_plot(coord: PlotCoord, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            base_id = get_base_id(cur, pid)
            cur.execute(
                "SELECT Is_Unlocked, Type FROM Plots WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            plot = cur.fetchone()
            if not plot:
                raise HTTPException(status_code=404, detail="Plot not found")
            if int(plot["Is_Unlocked"]) == 1:
                raise HTTPException(status_code=400, detail="Plot is already unlocked")

            house_lvl = get_building_level(cur, pid, "House")
            cur.execute("SELECT Coins, EXP FROM Player WHERE Player_ID = %s", (pid,))
            pl_row = cur.fetchone()
            coins = int(pl_row["Coins"])
            player_lvl = exp_to_level(int(pl_row["EXP"]))

            # Restriction 1: Must be adjacent (N/S/E/W) to an already-unlocked plot
            cur.execute(
                """
                SELECT COUNT(*) AS adj FROM Plots
                WHERE Base_ID = %s AND Is_Unlocked = 1
                  AND ((ABS(Pos_x - %s) = 1 AND Pos_y = %s)
                    OR (ABS(Pos_y - %s) = 1 AND Pos_x = %s))
                """,
                (base_id, coord.pos_x, coord.pos_y, coord.pos_y, coord.pos_x),
            )
            if int(cur.fetchone()["adj"]) == 0:
                raise HTTPException(status_code=400, detail="Plot must be adjacent (N/S/E/W) to an unlocked plot!")

            # Restriction 2: Level / House level gates for outer & rocky plots
            if plot["Type"] == "rocky" and player_lvl < 3 and house_lvl < 2:
                raise HTTPException(status_code=400, detail="Rocky plots require Player Level 3 or House Level 2!")
            is_outer = coord.pos_x in (0, 7) or coord.pos_y in (0, 5)
            if is_outer and player_lvl < 2 and house_lvl < 2:
                raise HTTPException(status_code=400, detail="Outer border plots require Player Level 2 or House Level 2!")

            cost = max(20, PLOT_UNLOCK_BASE_COST - (house_lvl - 1) * 5)
            if is_outer:
                cost += 15
            if plot["Type"] == "rocky":
                cost += 20
            if coins < cost:
                raise HTTPException(status_code=400, detail=f"Need {cost} coins to unlock (have {coins})")

            cur.execute("UPDATE Player SET Coins = Coins - %s, EXP = EXP + 10 WHERE Player_ID = %s", (cost, pid))
            cur.execute(
                "UPDATE Plots SET Is_Unlocked = 1 WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            bump_quest_progress(cur, pid, "UNLOCK_PLOT", None, 1)
            state = fetch_full_state(cur, pid)
    return {"message": f"Unlocked plot ({coord.pos_x},{coord.pos_y}) [{plot['Type']}] for {cost} coins!", "state": state}


@app.post("/farm/plant")
def plant_crop(payload: PlantPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            base_id = get_base_id(cur, pid)
            cur.execute("SELECT EXP FROM Player WHERE Player_ID = %s", (pid,))
            lvl = exp_to_level(int(cur.fetchone()["EXP"]))

            cur.execute(
                """
                SELECT p.Is_Unlocked, p.Type, h.ResourceName, h.BuildingName
                FROM Plots p
                JOIN Has h ON h.Base_ID = p.Base_ID AND h.Pos_x = p.Pos_x AND h.Pos_y = p.Pos_y
                WHERE p.Base_ID = %s AND p.Pos_x = %s AND p.Pos_y = %s
                """,
                (base_id, payload.pos_x, payload.pos_y),
            )
            plot = cur.fetchone()
            if not plot:
                raise HTTPException(status_code=404, detail="Plot not found")
            if int(plot["Is_Unlocked"]) == 0:
                raise HTTPException(status_code=400, detail="Unlock this plot first!")
            if plot["BuildingName"] is not None:
                raise HTTPException(status_code=400, detail="Cannot plant on a building tile")
            if plot["ResourceName"] is not None:
                raise HTTPException(status_code=400, detail="Plot already has a crop")

            cur.execute(
                "SELECT Category, Unlock_Level, Season FROM Resources WHERE ResourceName = %s",
                (payload.seed_name,),
            )
            res = cur.fetchone()
            if not res or res["Category"] != "seed":
                raise HTTPException(status_code=400, detail="Item is not a seed")
            if lvl < int(res["Unlock_Level"]):
                raise HTTPException(status_code=400, detail=f"Requires Player Level {res['Unlock_Level']}")

            remove_inventory_resource(cur, pid, payload.seed_name, 1, "plant")
            cur.execute(
                """
                UPDATE Has SET ResourceName = %s, Growth_Stage = 0, Planted_At = %s
                WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s
                """,
                (payload.seed_name, now_utc(), base_id, payload.pos_x, payload.pos_y),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 5 WHERE Player_ID = %s", (pid,))
            bump_quest_progress(cur, pid, "PLANT", None, 1)
            state = fetch_full_state(cur, pid)
    return {"message": f"Planted {payload.seed_name} on ({payload.pos_x},{payload.pos_y})", "state": state}


@app.post("/farm/water")
def water_plot(coord: PlotCoord, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            base_id = get_base_id(cur, pid)
            cur.execute("SELECT Water_Reserve FROM Player WHERE Player_ID = %s", (pid,))
            water_res = int(cur.fetchone()["Water_Reserve"])
            if water_res <= 0:
                raise HTTPException(status_code=400, detail="Out of water! Build/click a Well to refill.")

            cur.execute(
                "SELECT Is_Unlocked FROM Plots WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            plot = cur.fetchone()
            if not plot or int(plot["Is_Unlocked"]) == 0:
                raise HTTPException(status_code=400, detail="Plot not unlocked")

            cur.execute("UPDATE Player SET Water_Reserve = Water_Reserve - 1 WHERE Player_ID = %s", (pid,))
            cur.execute(
                "UPDATE Plots SET Water_PCT = 100 WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            cur.execute(
                "UPDATE Has SET Watered_At = %s WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (now_utc(), base_id, coord.pos_x, coord.pos_y),
            )
            state = fetch_full_state(cur, pid)
    return {"message": f"Watered plot ({coord.pos_x},{coord.pos_y}) (Water left: {water_res - 1})", "state": state}


@app.post("/farm/fertilize")
def fertilize_plot(coord: PlotCoord, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            base_id = get_base_id(cur, pid)
            remove_inventory_resource(cur, pid, "fertilizer", 1, "fertilize")
            cur.execute(
                "UPDATE Plots SET Nutrient_PCT = 100 WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            state = fetch_full_state(cur, pid)
    return {"message": f"Fertilized plot ({coord.pos_x},{coord.pos_y}) to 100% nutrients!", "state": state}


@app.post("/farm/harvest")
def harvest_plot(coord: PlotCoord, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            # Tick growth first
            advance_crop_growth(cur, pid)
            base_id = get_base_id(cur, pid)
            cur.execute("SELECT Current_Season FROM Player WHERE Player_ID = %s", (pid,))
            season = cur.fetchone()["Current_Season"]

            cur.execute(
                """
                SELECT h.ResourceName, h.Growth_Stage, p.Type AS Soil_Type, p.Nutrient_PCT, r.Produces_Resource
                FROM Has h
                JOIN Plots p ON p.Base_ID = h.Base_ID AND p.Pos_x = h.Pos_x AND p.Pos_y = h.Pos_y
                LEFT JOIN Resources r ON r.ResourceName = h.ResourceName
                WHERE h.Base_ID = %s AND h.Pos_x = %s AND h.Pos_y = %s
                """,
                (base_id, coord.pos_x, coord.pos_y),
            )
            plot = cur.fetchone()
            if not plot or not plot["ResourceName"]:
                raise HTTPException(status_code=400, detail="Nothing planted here")
            if int(plot["Growth_Stage"]) < 5:
                raise HTTPException(status_code=400, detail=f"Not ripe yet (stage {plot['Growth_Stage']}/5)")

            # Scythe tool bonus chance
            cur.execute("SELECT 1 FROM Inventory WHERE Player_ID = %s AND ToolName = 'scythe_basic' LIMIT 1", (pid,))
            has_scythe = cur.fetchone() is not None
            qty = 2 if (has_scythe and random.random() < 0.35) else 1
            produce = plot["Produces_Resource"] or str(plot["ResourceName"]).replace("seeds_", "")

            add_inventory_resource(cur, pid, produce, qty, "harvest")
            cur.execute(
                "INSERT INTO Harvest_History (Player_ID, ResourceName, Qty, Soil_Type, Season) VALUES (%s, %s, %s, %s, %s)",
                (pid, produce, qty, plot["Soil_Type"], season),
            )
            cur.execute(
                """
                UPDATE Has SET ResourceName = NULL, Growth_Stage = 0, Planted_At = NULL, Watered_At = NULL
                WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s
                """,
                (base_id, coord.pos_x, coord.pos_y),
            )
            cur.execute(
                "UPDATE Plots SET Water_PCT = 0, Nutrient_PCT = GREATEST(40, Nutrient_PCT - 15) WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (base_id, coord.pos_x, coord.pos_y),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 15 WHERE Player_ID = %s", (pid,))
            bump_quest_progress(cur, pid, "HARVEST", None, qty)
            state = fetch_full_state(cur, pid)
    return {"message": f"Harvested {qty} {produce}!", "state": state}


# ---------- Person 2: Settlement, Resources & Construction ----------

@app.post("/resources/gather")
def gather_resource(payload: GatherPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            rname = payload.resource_name
            qty = 1
            if rname == "wood":
                cur.execute("SELECT 1 FROM Inventory WHERE Player_ID = %s AND ToolName = 'axe_basic' LIMIT 1", (pid,))
                if cur.fetchone():
                    qty = 2
            elif rname in ("stone", "iron_ore"):
                cur.execute("SELECT 1 FROM Inventory WHERE Player_ID = %s AND ToolName = 'pickaxe_basic' LIMIT 1", (pid,))
                if cur.fetchone():
                    qty = 2

            add_inventory_resource(cur, pid, rname, qty, "gather")
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, 'GeneralStore', %s, %s, 0, 'GATHER')",
                (pid, rname, qty),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 6 WHERE Player_ID = %s", (pid,))
            bump_quest_progress(cur, pid, "GATHER", rname, qty)
            state = fetch_full_state(cur, pid)
    return {"message": f"Gathered +{qty} {rname}!", "state": state}


@app.get("/buildings/catalog")
def buildings_catalog():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT b.BuildingName, b.LevelReq, b.MaxLevel, b.Description, b.Base_Capacity,
                       COALESCE(e.Effort, 1) AS Effort
                FROM Buildings b
                LEFT JOIN Building_Cost_Effort e ON e.BuildingName = b.BuildingName
                ORDER BY b.LevelReq, b.BuildingName
                """
            )
            buildings = cur.fetchall()
            cur.execute("SELECT BuildingName, ResourceName, Qty FROM Building_Cost")
            costs = {}
            for c in cur.fetchall():
                costs.setdefault(c["BuildingName"], []).append({"ResourceName": c["ResourceName"], "Qty": int(c["Qty"])})
            cur.execute("SELECT BuildingName, Input FROM Buildings_Input")
            inputs = {}
            for x in cur.fetchall():
                inputs.setdefault(x["BuildingName"], []).append(x["Input"])
            cur.execute("SELECT BuildingName, Output FROM Buildings_Output")
            outputs = {}
            for x in cur.fetchall():
                outputs.setdefault(x["BuildingName"], []).append(x["Output"])
            out = []
            for b in buildings:
                bn = b["BuildingName"]
                row = serialize_row(b)
                row["Costs"] = costs.get(bn, [])
                row["Inputs"] = inputs.get(bn, [])
                row["Outputs"] = outputs.get(bn, [])
                out.append(row)
    return {"buildings": out}


@app.post("/buildings/place")
def place_building(payload: PlaceBuildingPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            base_id = get_base_id(cur, pid)
            cur.execute("SELECT EXP FROM Player WHERE Player_ID = %s", (pid,))
            lvl = exp_to_level(int(cur.fetchone()["EXP"]))

            cur.execute("SELECT BuildingName, LevelReq, MaxLevel FROM Buildings WHERE BuildingName = %s", (payload.building_name,))
            bdef = cur.fetchone()
            if not bdef:
                raise HTTPException(status_code=404, detail="Unknown building type")
            if lvl < int(bdef["LevelReq"]):
                raise HTTPException(status_code=400, detail=f"{payload.building_name} requires Player Level {bdef['LevelReq']}")

            if get_building_level(cur, pid, payload.building_name) >= 1:
                raise HTTPException(status_code=400, detail=f"{payload.building_name} already built! Use Upgrade instead.")

            cur.execute(
                """
                SELECT p.Is_Unlocked, h.ResourceName, h.BuildingName
                FROM Plots p
                JOIN Has h ON h.Base_ID = p.Base_ID AND h.Pos_x = p.Pos_x AND h.Pos_y = p.Pos_y
                WHERE p.Base_ID = %s AND p.Pos_x = %s AND p.Pos_y = %s
                """,
                (base_id, payload.pos_x, payload.pos_y),
            )
            plot = cur.fetchone()
            if not plot or int(plot["Is_Unlocked"]) == 0:
                raise HTTPException(status_code=400, detail="Plot must be unlocked to place a building")
            if plot["BuildingName"] is not None or plot["ResourceName"] is not None:
                raise HTTPException(status_code=400, detail="Plot must be empty before building here")

            cur.execute("SELECT ResourceName, Qty FROM Building_Cost WHERE BuildingName = %s", (payload.building_name,))
            costs = cur.fetchall()
            for c in costs:
                remove_inventory_resource(cur, pid, c["ResourceName"], int(c["Qty"]), f"build_{payload.building_name}")

            cur.execute(
                "UPDATE Has SET BuildingName = %s WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (payload.building_name, base_id, payload.pos_x, payload.pos_y),
            )
            cur.execute(
                "INSERT INTO Builds (Player_ID, BuildingName, B_Level) VALUES (%s, %s, 1)",
                (pid, payload.building_name),
            )
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, 'GeneralStore', NULL, 1, 0, 'BUILD')",
                (pid,),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 30 WHERE Player_ID = %s", (pid,))
            bump_quest_progress(cur, pid, "BUILD", payload.building_name, 1)
            state = fetch_full_state(cur, pid)
    return {"message": f"Built {payload.building_name} at ({payload.pos_x},{payload.pos_y})!", "state": state}


@app.post("/buildings/upgrade")
def upgrade_building(payload: UpgradeBuildingPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT MaxLevel FROM Buildings WHERE BuildingName = %s", (payload.building_name,))
            bdef = cur.fetchone()
            if not bdef:
                raise HTTPException(status_code=404, detail="Building not found")
            cur_lvl = get_building_level(cur, pid, payload.building_name)
            if cur_lvl == 0:
                raise HTTPException(status_code=400, detail=f"Build {payload.building_name} on a plot first!")
            if cur_lvl >= int(bdef["MaxLevel"]):
                raise HTTPException(status_code=400, detail=f"{payload.building_name} is already Max Level ({bdef['MaxLevel']})")

            cur.execute("SELECT ResourceName, Qty FROM Building_Cost WHERE BuildingName = %s", (payload.building_name,))
            for c in cur.fetchall():
                remove_inventory_resource(cur, pid, c["ResourceName"], int(c["Qty"]) * cur_lvl, f"upgrade_{payload.building_name}")

            new_lvl = cur_lvl + 1
            cur.execute(
                "UPDATE Builds SET B_Level = %s WHERE Player_ID = %s AND BuildingName = %s",
                (new_lvl, pid, payload.building_name),
            )
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, 'GeneralStore', NULL, 1, 0, 'UPGRADE')",
                (pid,),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 35 WHERE Player_ID = %s", (pid,))
            state = fetch_full_state(cur, pid)
    return {"message": f"Upgraded {payload.building_name} to Lv{new_lvl}!", "state": state}


@app.post("/buildings/sawmill/convert")
def sawmill_convert(payload: SawmillPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            lvl = get_building_level(cur, pid, "Sawmill")
            if lvl < 1:
                raise HTTPException(status_code=400, detail="Build a Sawmill first (unlocks at Level 2)!")
            wood_needed = 2 * payload.batches
            planks_out = payload.batches * lvl
            remove_inventory_resource(cur, pid, "wood", wood_needed, "sawmill_in")
            add_inventory_resource(cur, pid, "planks", planks_out, "sawmill_out")
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, 'GeneralStore', 'planks', %s, 0, 'CONVERT')",
                (pid, planks_out),
            )
            cur.execute("UPDATE Player SET EXP = EXP + %s WHERE Player_ID = %s", (8 * payload.batches, pid))
            bump_quest_progress(cur, pid, "CONVERT", "planks", planks_out)
            state = fetch_full_state(cur, pid)
    return {"message": f"Sawmill converted {wood_needed} wood -> {planks_out} planks!", "state": state}


@app.post("/buildings/well/draw")
def well_draw(pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            lvl = get_building_level(cur, pid, "Well")
            gain = 5 + (lvl * 5 if lvl >= 1 else 0)
            max_water = 20 + lvl * 15
            cur.execute(
                "UPDATE Player SET Water_Reserve = LEAST(%s, Water_Reserve + %s) WHERE Player_ID = %s",
                (max_water, gain, pid),
            )
            state = fetch_full_state(cur, pid)
    return {"message": f"Drew water! Water reserve: {state['player']['Water_Reserve']}/{max_water}", "state": state}


# ---------- Person 3: Marketplace (3 Shops), Economy & Quests ----------

@app.get("/market/shops")
def market_shops(pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Current_Season, EXP FROM Player WHERE Player_ID = %s", (pid,))
            pl = cur.fetchone()
            season = pl["Current_Season"]
            market_lvl = get_building_level(cur, pid, "Market")

            cur.execute("SELECT * FROM MarketPlace ORDER BY MarketName")
            markets = [serialize_row(r) for r in cur.fetchall()]

            cur.execute("SELECT * FROM Resources ORDER BY Category, ResourceName")
            res_out = []
            for r in cur.fetchall():
                sr = serialize_row(r)
                sr["Dynamic_Buy"] = get_dynamic_price(int(r["Buy_Price"]), r["Season"], season, market_lvl, is_sell=False)
                sr["Dynamic_Sell"] = get_dynamic_price(int(r["Base_Price"]), r["Season"], season, market_lvl, is_sell=True)
                res_out.append(sr)

            cur.execute("SELECT * FROM Tools ORDER BY UnlockLevel, ToolName")
            tools = [serialize_row(t) for t in cur.fetchall()]

            cur.execute("SELECT * FROM FarmersShop LIMIT 1")
            fs = cur.fetchone()
            cur.execute("SELECT * FROM HardwareDepot LIMIT 1")
            hd = cur.fetchone()
            cur.execute("SELECT * FROM GeneralStore LIMIT 1")
            gs = cur.fetchone()

    return {
        "season": season,
        "market_level": market_lvl,
        "markets": markets,
        "stock": {"FarmersShop": fs, "HardwareDepot": hd, "GeneralStore": gs},
        "resources": res_out,
        "tools": tools,
    }


@app.post("/market/buy")
def market_buy(payload: MarketBuyPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT Coins, EXP, Current_Season FROM Player WHERE Player_ID = %s", (pid,))
            pl = cur.fetchone()
            coins = int(pl["Coins"])
            lvl = exp_to_level(int(pl["EXP"]))
            season = pl["Current_Season"]

            if payload.market_name not in ("FarmersShop", "HardwareDepot", "GeneralStore"):
                raise HTTPException(status_code=400, detail=f"Unknown shop: {payload.market_name}")

            if payload.item_type == "resource":
                cur.execute("SELECT * FROM Resources WHERE ResourceName = %s", (payload.item_name,))
                res = cur.fetchone()
                if not res:
                    raise HTTPException(status_code=404, detail="Resource not found")
                if payload.market_name == "HardwareDepot":
                    raise HTTPException(status_code=400, detail="Hardware Depot only sells tools")
                if payload.market_name == "FarmersShop" and res["Category"] not in ("seed", "misc"):
                    raise HTTPException(status_code=400, detail="Farmers Shop only sells seeds and farming supplies")
                if lvl < int(res["Unlock_Level"]):
                    raise HTTPException(status_code=400, detail=f"Requires Level {res['Unlock_Level']}")
                if res["Category"] == "seed":
                    if payload.market_name == "FarmersShop":
                        cur.execute("SELECT StockOfSeeds FROM FarmersShop LIMIT 1")
                        stock_row = cur.fetchone()
                        if not stock_row or int(stock_row["StockOfSeeds"]) < payload.qty:
                            have_s = int(stock_row["StockOfSeeds"]) if stock_row else 0
                            raise HTTPException(status_code=400, detail=f"Farmers Shop only has {have_s} seeds left (advance season to restock)")
                    elif payload.market_name == "GeneralStore":
                        cur.execute("SELECT StockOfSeeds FROM GeneralStore LIMIT 1")
                        stock_row = cur.fetchone()
                        if not stock_row or int(stock_row["StockOfSeeds"]) < payload.qty:
                            have_s = int(stock_row["StockOfSeeds"]) if stock_row else 0
                            raise HTTPException(status_code=400, detail=f"General Store only has {have_s} seeds left (advance season to restock)")
                unit = get_dynamic_price(int(res["Buy_Price"]), res["Season"], season, 0, is_sell=False)
                total = unit * payload.qty
                if coins < total:
                    raise HTTPException(status_code=400, detail=f"Need {total} coins (have {coins})")
                cur.execute("UPDATE Player SET Coins = Coins - %s WHERE Player_ID = %s", (total, pid))
                add_inventory_resource(cur, pid, payload.item_name, payload.qty, f"buy_{payload.market_name}")
                if res["Category"] == "seed":
                    if payload.market_name == "FarmersShop":
                        cur.execute("UPDATE FarmersShop SET StockOfSeeds = GREATEST(0, StockOfSeeds - %s)", (payload.qty,))
                    elif payload.market_name == "GeneralStore":
                        cur.execute("UPDATE GeneralStore SET StockOfSeeds = GREATEST(0, StockOfSeeds - %s)", (payload.qty,))
                cur.execute(
                    "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, %s, %s, %s, %s, 'BUY')",
                    (pid, payload.market_name, payload.item_name, payload.qty, total),
                )
            else:
                if payload.market_name == "FarmersShop":
                    raise HTTPException(status_code=400, detail="Farmers Shop does not sell tools — visit Hardware Depot or General Store")
                cur.execute("SELECT * FROM Tools WHERE ToolName = %s", (payload.item_name,))
                tool = cur.fetchone()
                if not tool:
                    raise HTTPException(status_code=404, detail="Tool not found")
                if lvl < int(tool["UnlockLevel"]):
                    raise HTTPException(status_code=400, detail=f"Requires Level {tool['UnlockLevel']}")
                if payload.market_name == "HardwareDepot":
                    cur.execute("SELECT StockOfTools FROM HardwareDepot LIMIT 1")
                    stock_row = cur.fetchone()
                    if not stock_row or int(stock_row["StockOfTools"]) < payload.qty:
                        have_t = int(stock_row["StockOfTools"]) if stock_row else 0
                        raise HTTPException(status_code=400, detail=f"Hardware Depot only has {have_t} tools left (advance season to restock)")
                elif payload.market_name == "GeneralStore":
                    cur.execute("SELECT StockOfTools FROM GeneralStore LIMIT 1")
                    stock_row = cur.fetchone()
                    if not stock_row or int(stock_row["StockOfTools"]) < payload.qty:
                        have_t = int(stock_row["StockOfTools"]) if stock_row else 0
                        raise HTTPException(status_code=400, detail=f"General Store only has {have_t} tools left (advance season to restock)")
                total = int(tool["Buy_Price"]) * payload.qty
                if coins < total:
                    raise HTTPException(status_code=400, detail=f"Need {total} coins (have {coins})")
                cur.execute("UPDATE Player SET Coins = Coins - %s WHERE Player_ID = %s", (total, pid))
                add_inventory_tool(cur, pid, payload.item_name, payload.qty)
                if payload.market_name == "HardwareDepot":
                    cur.execute("UPDATE HardwareDepot SET StockOfTools = GREATEST(0, StockOfTools - %s)", (payload.qty,))
                elif payload.market_name == "GeneralStore":
                    cur.execute("UPDATE GeneralStore SET StockOfTools = GREATEST(0, StockOfTools - %s)", (payload.qty,))
                cur.execute(
                    "INSERT INTO Trade (Player_ID, MarketName, ToolName, Qty, Price, Action) VALUES (%s, %s, %s, %s, %s, 'BUY')",
                    (pid, payload.market_name, payload.item_name, payload.qty, total),
                )

            bump_quest_progress(cur, pid, "TRADE", None, 1)
            state = fetch_full_state(cur, pid)
    return {"message": f"Bought {payload.qty} {payload.item_name} at {payload.market_name} for {total} coins", "state": state}


@app.post("/market/sell")
def market_sell(payload: MarketSellPayload, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            if payload.market_name not in ("FarmersShop", "GeneralStore"):
                raise HTTPException(status_code=400, detail="Hardware Depot only deals in tools — sell items at Farmers Shop or General Store")
            cur.execute("SELECT Current_Season FROM Player WHERE Player_ID = %s", (pid,))
            season = cur.fetchone()["Current_Season"]
            market_lvl = get_building_level(cur, pid, "Market")

            cur.execute("SELECT * FROM Resources WHERE ResourceName = %s", (payload.resource_name,))
            res = cur.fetchone()
            if not res:
                raise HTTPException(status_code=404, detail="Resource not found")
            if payload.market_name == "FarmersShop" and res["Category"] not in ("seed", "misc", "produce"):
                raise HTTPException(status_code=400, detail="Farmers Shop only accepts crops, seeds, and farm supplies")

            remove_inventory_resource(cur, pid, payload.resource_name, payload.qty, f"sell_{payload.market_name}")
            unit = get_dynamic_price(int(res["Base_Price"]), res["Season"], season, market_lvl, is_sell=True)
            earned = unit * payload.qty
            cur.execute("UPDATE Player SET Coins = Coins + %s, EXP = EXP + 5 WHERE Player_ID = %s", (earned, pid))
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ResourceName, Qty, Price, Action) VALUES (%s, %s, %s, %s, %s, 'SELL')",
                (pid, payload.market_name, payload.resource_name, payload.qty, earned),
            )
            bump_quest_progress(cur, pid, "TRADE", None, 1)
            state = fetch_full_state(cur, pid)
    return {"message": f"Sold {payload.qty} {payload.resource_name} for {earned} coins!", "state": state}


@app.get("/market/trades")
def get_trades(pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT * FROM Trade WHERE Player_ID = %s ORDER BY Tr_ID DESC LIMIT 30",
                (pid,),
            )
            return {"trades": [serialize_row(r) for r in cur.fetchall()]}


# ---------- Town Crafter / Blacksmith ----------

@app.get("/crafter/recipes")
def crafter_recipes():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT ToolName, UnlockLevel, AttributeBonus FROM Tools")
            tool_meta = {r["ToolName"]: r for r in cur.fetchall()}
    out = []
    for tool_name, info in CRAFT_RECIPES.items():
        meta = tool_meta.get(tool_name, {})
        out.append({
            "ToolName": tool_name,
            "UnlockLevel": int(meta.get("UnlockLevel", 1)),
            "AttributeBonus": int(meta.get("AttributeBonus", 1)),
            "Description": info["desc"],
            "Ingredients": [{"ResourceName": k, "Qty": v} for k, v in info["ingredients"].items()],
        })
    return {"recipes": out}


@app.post("/crafter/craft")
def craft_tool(payload: CraftPayload, pid: int = Depends(current_player_id)):
    recipe = CRAFT_RECIPES.get(payload.tool_name)
    if not recipe:
        raise HTTPException(status_code=404, detail="Unknown crafting recipe")
    with get_conn() as conn:
        with conn.cursor() as cur:
            # Enforce Tools.UnlockLevel restriction from MySQL
            cur.execute("SELECT EXP FROM Player WHERE Player_ID = %s", (pid,))
            player_lvl = exp_to_level(int(cur.fetchone()["EXP"]))
            cur.execute("SELECT UnlockLevel FROM Tools WHERE ToolName = %s", (payload.tool_name,))
            trow = cur.fetchone()
            req_lvl = int(trow["UnlockLevel"]) if trow else 1
            if player_lvl < req_lvl:
                raise HTTPException(
                    status_code=400,
                    detail=f"LOCKED: {payload.tool_name} requires Player Level {req_lvl} (you are Level {player_lvl})",
                )
            for rname, qty in recipe["ingredients"].items():
                remove_inventory_resource(cur, pid, rname, qty, f"craft_{payload.tool_name}")
            add_inventory_tool(cur, pid, payload.tool_name, 1)
            cur.execute(
                "INSERT INTO Trade (Player_ID, MarketName, ToolName, Qty, Price, Action) VALUES (%s, 'HardwareDepot', %s, 1, 0, 'CONVERT')",
                (pid, payload.tool_name),
            )
            cur.execute("UPDATE Player SET EXP = EXP + 20 WHERE Player_ID = %s", (pid,))
            state = fetch_full_state(cur, pid)
    return {"message": f"Crafted {payload.tool_name} at Town Forge!", "state": state}


@app.post("/quests/{quest_id}/claim")
def claim_quest(quest_id: int, pid: int = Depends(current_player_id)):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT q.Title, q.Reward_Coins, q.Reward_EXP, qp.Completed, qp.Claimed
                FROM Quests q
                JOIN Quest_Progress qp ON qp.Quest_ID = q.Quest_ID AND qp.Player_ID = %s
                WHERE q.Quest_ID = %s
                """,
                (pid, quest_id),
            )
            row = cur.fetchone()
            if not row:
                raise HTTPException(status_code=400, detail="Quest not started or completed yet")
            if int(row["Completed"]) != 1:
                raise HTTPException(status_code=400, detail="Quest not completed yet")
            if int(row["Claimed"]) == 1:
                raise HTTPException(status_code=400, detail="Reward already claimed")

            cur.execute(
                "UPDATE Quest_Progress SET Claimed = 1 WHERE Player_ID = %s AND Quest_ID = %s",
                (pid, quest_id),
            )
            cur.execute(
                "UPDATE Player SET Coins = Coins + %s, EXP = EXP + %s WHERE Player_ID = %s",
                (int(row["Reward_Coins"]), int(row["Reward_EXP"]), pid),
            )
            state = fetch_full_state(cur, pid)
    return {
        "message": f"Claimed '{row['Title']}': +{row['Reward_Coins']} coins, +{row['Reward_EXP']} EXP!",
        "state": state,
    }


# ---------- SQL Analytics (Persons 1, 2, 3) ----------

ANALYTICS_QUERIES = {
    "crop-profitability": """
        SELECT s.ResourceName AS Seed, s.Produces_Resource AS Crop, s.GrowTime AS GrowSec,
               s.Season, s.Buy_Price AS SeedCost, p.Base_Price AS SellPrice,
               (p.Base_Price - s.Buy_Price) AS NetProfit,
               ROUND((p.Base_Price - s.Buy_Price) / GREATEST(1, s.GrowTime), 2) AS ProfitPerSec
        FROM Resources s
        JOIN Resources p ON p.ResourceName = s.Produces_Resource
        WHERE s.Category = 'seed'
        ORDER BY ProfitPerSec DESC
    """,
    "production-stats": """
        SELECT ResourceName, COUNT(*) AS HarvestEvents, SUM(Qty) AS TotalHarvested,
               GROUP_CONCAT(DISTINCT Soil_Type) AS SoilTypes
        FROM Harvest_History
        GROUP BY ResourceName
        ORDER BY TotalHarvested DESC
    """,
    "building-summary": """
        SELECT b.BuildingName, b.LevelReq, b.MaxLevel, COALESCE(e.Effort, 1) AS Effort,
               GROUP_CONCAT(CONCAT(c.ResourceName, ' x', c.Qty) SEPARATOR ', ') AS Costs,
               MAX(o.Output) AS OutputType
        FROM Buildings b
        LEFT JOIN Building_Cost_Effort e ON e.BuildingName = b.BuildingName
        LEFT JOIN Building_Cost c ON c.BuildingName = b.BuildingName
        LEFT JOIN Buildings_Output o ON o.BuildingName = b.BuildingName
        GROUP BY b.BuildingName, b.LevelReq, b.MaxLevel, e.Effort
        ORDER BY b.LevelReq, b.BuildingName
    """,
    "resource-flows": """
        SELECT ResourceName,
               SUM(CASE WHEN Qty_Delta > 0 THEN Qty_Delta ELSE 0 END) AS Produced,
               SUM(CASE WHEN Qty_Delta < 0 THEN -Qty_Delta ELSE 0 END) AS Consumed,
               SUM(Qty_Delta) AS NetChange
        FROM Resource_Logs
        GROUP BY ResourceName
        ORDER BY NetChange DESC
    """,
    "economy-stats": """
        SELECT MarketName, Action, COUNT(*) AS TxCount, SUM(Qty) AS TotalUnits, SUM(Price) AS TotalCoins
        FROM Trade
        WHERE Action IN ('BUY', 'SELL')
        GROUP BY MarketName, Action
        ORDER BY TotalCoins DESC
    """,
    "quest-summary": """
        SELECT q.Quest_ID, q.Title, q.Target_Qty,
               COALESCE(SUM(qp.Completed), 0) AS PlayersCompleted,
               COALESCE(SUM(qp.Claimed), 0) AS PlayersClaimed
        FROM Quests q
        LEFT JOIN Quest_Progress qp ON qp.Quest_ID = q.Quest_ID
        GROUP BY q.Quest_ID, q.Title, q.Target_Qty
        ORDER BY q.Quest_ID
    """,
}


@app.get("/analytics/{query_name}")
def run_analytics(query_name: str):
    sql = ANALYTICS_QUERIES.get(query_name)
    if not sql:
        raise HTTPException(status_code=400, detail=f"Unknown query. Options: {', '.join(ANALYTICS_QUERIES.keys())}")
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            rows = [serialize_row(r) for r in cur.fetchall()]
    return {"query": query_name, "sql": sql.strip(), "rows": rows}


# ---------- Live SQL CRUD Demo Panel & Full Table Inspector ----------

@app.get("/crud/records")
def crud_read():
    sql = "SELECT Record_ID, Title, Category, Value_Int, Notes, Created_At, Updated_At FROM Demo_Records ORDER BY Record_ID DESC"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            rows = [serialize_row(r) for r in cur.fetchall()]
    return {"operation": "READ", "sql": sql, "rows": rows}


@app.post("/crud/records")
def crud_create(payload: DemoRecordPayload):
    sql = "INSERT INTO Demo_Records (Title, Category, Value_Int, Notes) VALUES (%s, %s, %s, %s)"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, (payload.title.strip(), payload.category.strip(), payload.value_int, payload.notes.strip()))
            rid = int(cur.lastrowid)
            cur.execute("SELECT * FROM Demo_Records WHERE Record_ID = %s", (rid,))
            rec = serialize_row(cur.fetchone())
    preview = f"INSERT INTO Demo_Records (Title, Category, Value_Int, Notes) VALUES ('{payload.title.strip()}', '{payload.category.strip()}', {payload.value_int}, '{payload.notes.strip()}');"
    return {"operation": "CREATE", "sql": preview, "record": rec}


@app.put("/crud/records/{record_id}")
def crud_update(record_id: int, payload: DemoRecordPayload):
    sql = "UPDATE Demo_Records SET Title = %s, Category = %s, Value_Int = %s, Notes = %s WHERE Record_ID = %s"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, (payload.title.strip(), payload.category.strip(), payload.value_int, payload.notes.strip(), record_id))
            if cur.rowcount == 0:
                raise HTTPException(status_code=404, detail="Record not found")
            cur.execute("SELECT * FROM Demo_Records WHERE Record_ID = %s", (record_id,))
            rec = serialize_row(cur.fetchone())
    preview = f"UPDATE Demo_Records SET Title='{payload.title.strip()}', Category='{payload.category.strip()}', Value_Int={payload.value_int}, Notes='{payload.notes.strip()}' WHERE Record_ID={record_id};"
    return {"operation": "UPDATE", "sql": preview, "record": rec}


@app.delete("/crud/records/{record_id}")
def crud_delete(record_id: int):
    sql = "DELETE FROM Demo_Records WHERE Record_ID = %s"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, (record_id,))
            if cur.rowcount == 0:
                raise HTTPException(status_code=404, detail="Record not found")
    return {"operation": "DELETE", "sql": f"DELETE FROM Demo_Records WHERE Record_ID = {record_id};", "deleted_id": record_id}


@app.get("/crud/table/{table_name}")
def inspect_table(table_name: str):
    sql = SAFE_TABLES.get(table_name)
    if not sql:
        raise HTTPException(status_code=400, detail=f"Table not allowed: {table_name}")
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            rows = [serialize_row(r) for r in cur.fetchall()]
    return {"table": table_name, "sql": sql, "rows": rows}
