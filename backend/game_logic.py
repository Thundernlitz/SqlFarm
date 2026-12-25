from datetime import datetime, timezone
from fastapi import HTTPException

GRID_W = 8
GRID_H = 6
MAX_SLOTS = 24
SEASONS = ("spring", "summer", "fall", "winter")

SOIL_GROW_MULT = {
    "fertile": 1.35,
    "normal": 1.0,
    "dry": 0.78,
    "rocky": 0.65,
    "sandy": 0.85,
}

PLOT_UNLOCK_BASE_COST = 35


def now_utc() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def serialize_row(row: dict) -> dict:
    return {
        k: (v.isoformat(sep=" ", timespec="seconds") if isinstance(v, datetime) else v)
        for k, v in row.items()
    }


def exp_to_level(exp: int) -> int:
    return 1 + max(0, int(exp)) // 100


def get_base_id(cur, player_id: int) -> int:
    cur.execute("SELECT Base_ID FROM Base WHERE Player_ID = %s", (player_id,))
    row = cur.fetchone()
    if row:
        return int(row["Base_ID"])

    cur.execute("INSERT INTO Base (Player_ID) VALUES (%s)", (player_id,))
    base_id = int(cur.lastrowid)

    # Create 8x6 settlement & farm grid with varied soil types
    for py in range(GRID_H):
        for px in range(GRID_W):
            is_unlocked = 1 if (1 <= px <= 4 and 1 <= py <= 3) else 0
            if px <= 2 and py <= 2:
                soil = "fertile"
            elif px >= 6 and py <= 2:
                soil = "rocky"
            elif py == 5:
                soil = "sandy"
            elif px == 5:
                soil = "dry"
            else:
                soil = "normal"
            cur.execute(
                """
                INSERT INTO Plots (Base_ID, Pos_x, Pos_y, Nutrient_PCT, Water_PCT, Is_Unlocked, Type)
                VALUES (%s, %s, %s, 100, 0, %s, %s)
                """,
                (base_id, px, py, is_unlocked, soil),
            )
            cur.execute(
                """
                INSERT INTO Has (Base_ID, Pos_x, Pos_y, ResourceName, BuildingName, Growth_Stage)
                VALUES (%s, %s, %s, NULL, NULL, 0)
                """,
                (base_id, px, py),
            )

    # Starter House & Warehouse on two unlocked tiles
    cur.execute(
        "UPDATE Has SET BuildingName = 'House' WHERE Base_ID = %s AND Pos_x = 1 AND Pos_y = 1",
        (base_id,),
    )
    cur.execute(
        "UPDATE Has SET BuildingName = 'Warehouse' WHERE Base_ID = %s AND Pos_x = 1 AND Pos_y = 2",
        (base_id,),
    )
    return base_id


def get_storage_stats(cur, player_id: int) -> tuple[int, int]:
    """Returns (used_units, max_capacity). Warehouse level scales capacity."""
    cur.execute(
        "SELECT B_Level FROM Builds WHERE Player_ID = %s AND BuildingName = 'Warehouse'",
        (player_id,),
    )
    row = cur.fetchone()
    wh_level = int(row["B_Level"]) if row else 0
    max_cap = 60 + wh_level * 40
    cur.execute(
        "SELECT COALESCE(SUM(Quantity), 0) AS total FROM Inventory WHERE Player_ID = %s",
        (player_id,),
    )
    used = int(cur.fetchone()["total"])
    return used, max_cap


def get_building_level(cur, player_id: int, building_name: str) -> int:
    cur.execute(
        "SELECT B_Level FROM Builds WHERE Player_ID = %s AND BuildingName = %s",
        (player_id, building_name),
    )
    row = cur.fetchone()
    return int(row["B_Level"]) if row else 0


def log_resource(cur, player_id: int, resource_name: str, qty_delta: int, source: str):
    cur.execute(
        "INSERT INTO Resource_Logs (Player_ID, ResourceName, Qty_Delta, Source) VALUES (%s, %s, %s, %s)",
        (player_id, resource_name, qty_delta, source),
    )


def find_free_slot(cur, player_id: int) -> int:
    cur.execute("SELECT SlotNumber FROM Inventory WHERE Player_ID = %s", (player_id,))
    used = {int(r["SlotNumber"]) for r in cur.fetchall()}
    for i in range(MAX_SLOTS):
        if i not in used:
            return i
    raise HTTPException(status_code=400, detail="Inventory slots full (24/24)")


def add_inventory_resource(cur, player_id: int, resource_name: str, qty: int, source: str = "system"):
    if qty <= 0:
        return
    used, cap = get_storage_stats(cur, player_id)
    if used + qty > cap:
        raise HTTPException(
            status_code=400,
            detail=f"Storage full ({used}/{cap}). Upgrade Warehouse to hold more items!",
        )
    cur.execute(
        "SELECT SlotNumber FROM Inventory WHERE Player_ID = %s AND ResourceName = %s LIMIT 1",
        (player_id, resource_name),
    )
    existing = cur.fetchone()
    if existing:
        cur.execute(
            "UPDATE Inventory SET Quantity = Quantity + %s WHERE Player_ID = %s AND SlotNumber = %s",
            (qty, player_id, existing["SlotNumber"]),
        )
    else:
        slot = find_free_slot(cur, player_id)
        cur.execute(
            "INSERT INTO Inventory (Player_ID, SlotNumber, Quantity, ResourceName, ToolName) VALUES (%s, %s, %s, %s, NULL)",
            (player_id, slot, qty, resource_name),
        )
    log_resource(cur, player_id, resource_name, qty, source)


def add_inventory_tool(cur, player_id: int, tool_name: str, qty: int = 1):
    cur.execute(
        "SELECT SlotNumber FROM Inventory WHERE Player_ID = %s AND ToolName = %s LIMIT 1",
        (player_id, tool_name),
    )
    existing = cur.fetchone()
    if existing:
        cur.execute(
            "UPDATE Inventory SET Quantity = Quantity + %s WHERE Player_ID = %s AND SlotNumber = %s",
            (qty, player_id, existing["SlotNumber"]),
        )
        return
    slot = find_free_slot(cur, player_id)
    cur.execute(
        "INSERT INTO Inventory (Player_ID, SlotNumber, Quantity, ResourceName, ToolName) VALUES (%s, %s, %s, NULL, %s)",
        (player_id, slot, qty, tool_name),
    )


def remove_inventory_resource(cur, player_id: int, resource_name: str, qty: int, source: str = "system"):
    cur.execute(
        "SELECT SlotNumber, Quantity FROM Inventory WHERE Player_ID = %s AND ResourceName = %s ORDER BY SlotNumber",
        (player_id, resource_name),
    )
    rows = cur.fetchall()
    have = sum(int(r["Quantity"]) for r in rows)
    if have < qty:
        raise HTTPException(status_code=400, detail=f"Not enough {resource_name} (have {have}, need {qty})")
    remaining = qty
    for r in rows:
        if remaining <= 0:
            break
        q = int(r["Quantity"])
        if q <= remaining:
            cur.execute("DELETE FROM Inventory WHERE Player_ID = %s AND SlotNumber = %s", (player_id, r["SlotNumber"]))
            remaining -= q
        else:
            cur.execute(
                "UPDATE Inventory SET Quantity = Quantity - %s WHERE Player_ID = %s AND SlotNumber = %s",
                (remaining, player_id, r["SlotNumber"]),
            )
            remaining = 0
    log_resource(cur, player_id, resource_name, -qty, source)


def get_dynamic_price(base_price: int, item_season: str, current_season: str, market_level: int = 0, is_sell: bool = False) -> int:
    price = float(base_price)
    if item_season == current_season:
        price *= 1.25 if is_sell else 0.90
    elif item_season != "all" and item_season != current_season:
        price *= 0.90 if is_sell else 1.15
    if is_sell and market_level > 0:
        price *= 1.0 + 0.10 * market_level
    return max(1, round(price))


def bump_quest_progress(cur, player_id: int, obj_type: str, target_name: str | None = None, delta: int = 1):
    cur.execute("SELECT Quest_ID, Target_Name, Target_Qty FROM Quests WHERE Objective_Type = %s", (obj_type,))
    for q in cur.fetchall():
        if q["Target_Name"] is not None and q["Target_Name"] != target_name:
            continue
        qid = int(q["Quest_ID"])
        target_qty = int(q["Target_Qty"])
        cur.execute(
            """
            INSERT INTO Quest_Progress (Player_ID, Quest_ID, Current_Qty, Completed, Claimed)
            VALUES (%s, %s, %s, %s, 0)
            ON DUPLICATE KEY UPDATE
                Current_Qty = LEAST(%s, Current_Qty + %s),
                Completed = IF(LEAST(%s, Current_Qty + %s) >= %s, 1, Completed)
            """,
            (player_id, qid, min(target_qty, delta), 1 if delta >= target_qty else 0,
             target_qty, delta, target_qty, delta, target_qty),
        )


def advance_crop_growth(cur, player_id: int):
    base_id = get_base_id(cur, player_id)
    cur.execute("SELECT Current_Season FROM Player WHERE Player_ID = %s", (player_id,))
    current_season = cur.fetchone()["Current_Season"]
    current = now_utc()

    cur.execute(
        """
        SELECT h.Pos_x, h.Pos_y, h.ResourceName, h.Growth_Stage, h.Watered_At,
               p.Water_PCT, p.Nutrient_PCT, p.Type AS Soil_Type,
               r.GrowTime, r.Season
        FROM Has h
        JOIN Plots p ON p.Base_ID = h.Base_ID AND p.Pos_x = h.Pos_x AND p.Pos_y = h.Pos_y
        JOIN Resources r ON r.ResourceName = h.ResourceName
        WHERE h.Base_ID = %s AND h.ResourceName IS NOT NULL AND h.BuildingName IS NULL
        """,
        (base_id,),
    )
    for row in cur.fetchall():
        if not row["Watered_At"] or int(row["Water_PCT"]) <= 0:
            continue
        grow_time = max(1, int(row["GrowTime"] or 18))
        soil_mult = SOIL_GROW_MULT.get(str(row["Soil_Type"]), 1.0)
        season_mult = 1.25 if row["Season"] in (current_season, "all") else 0.75
        nutrient_mult = 0.65 + 0.35 * (int(row["Nutrient_PCT"]) / 100.0)
        effective_time = max(4.0, grow_time / (soil_mult * season_mult * nutrient_mult))

        elapsed = (current - row["Watered_At"]).total_seconds()
        target_stage = min(5, int((elapsed / effective_time) * 5))
        new_stage = max(int(row["Growth_Stage"]), target_stage)
        new_water = max(0, int(100 - (elapsed / (effective_time * 1.5)) * 100))

        if new_stage != int(row["Growth_Stage"]) or new_water != int(row["Water_PCT"]):
            cur.execute(
                "UPDATE Has SET Growth_Stage = %s WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (new_stage, base_id, row["Pos_x"], row["Pos_y"]),
            )
            cur.execute(
                "UPDATE Plots SET Water_PCT = %s WHERE Base_ID = %s AND Pos_x = %s AND Pos_y = %s",
                (new_water, base_id, row["Pos_x"], row["Pos_y"]),
            )


def fetch_full_state(cur, player_id: int) -> dict:
    advance_crop_growth(cur, player_id)
    base_id = get_base_id(cur, player_id)

    cur.execute(
        """
        SELECT Player_ID, PlayerName, Coins, EXP, Pos_x, Pos_y,
               Water_Reserve, Current_Season, Day_Number, Updated_At
        FROM Player WHERE Player_ID = %s
        """,
        (player_id,),
    )
    player = serialize_row(cur.fetchone())
    player["Level"] = exp_to_level(int(player["EXP"]))

    used, cap = get_storage_stats(cur, player_id)
    player["Storage_Used"] = used
    player["Storage_Cap"] = cap
    well_lvl = get_building_level(cur, player_id, "Well")
    player["Water_Cap"] = 20 + well_lvl * 15

    cur.execute(
        """
        SELECT p.Pos_x, p.Pos_y, p.Nutrient_PCT, p.Water_PCT, p.Is_Unlocked, p.Type,
               h.ResourceName, h.BuildingName, h.Growth_Stage, h.Planted_At, h.Watered_At,
               r.Produces_Resource, r.GrowTime, r.Season AS Crop_Season
        FROM Plots p
        LEFT JOIN Has h ON h.Base_ID = p.Base_ID AND h.Pos_x = p.Pos_x AND h.Pos_y = p.Pos_y
        LEFT JOIN Resources r ON r.ResourceName = h.ResourceName
        WHERE p.Base_ID = %s
        ORDER BY p.Pos_y, p.Pos_x
        """,
        (base_id,),
    )
    plots = [serialize_row(r) for r in cur.fetchall()]

    cur.execute(
        """
        SELECT i.SlotNumber, i.Quantity, i.ResourceName, i.ToolName,
               r.Category, r.Base_Price, r.Buy_Price, r.Season,
               t.AttributeBonus
        FROM Inventory i
        LEFT JOIN Resources r ON r.ResourceName = i.ResourceName
        LEFT JOIN Tools t ON t.ToolName = i.ToolName
        WHERE i.Player_ID = %s
        ORDER BY i.SlotNumber
        """,
        (player_id,),
    )
    inventory = [serialize_row(r) for r in cur.fetchall()]

    cur.execute(
        """
        SELECT b.BuildingName, b.B_Level, bd.MaxLevel, bd.Description
        FROM Builds b
        JOIN Buildings bd ON bd.BuildingName = b.BuildingName
        WHERE b.Player_ID = %s
        ORDER BY b.BuildingName
        """,
        (player_id,),
    )
    builds = [serialize_row(r) for r in cur.fetchall()]

    cur.execute(
        """
        SELECT q.Quest_ID, q.Title, q.Objective_Type, q.Target_Name, q.Target_Qty,
               q.Reward_Coins, q.Reward_EXP, q.Description,
               COALESCE(qp.Current_Qty, 0) AS Current_Qty,
               COALESCE(qp.Completed, 0) AS Completed,
               COALESCE(qp.Claimed, 0) AS Claimed
        FROM Quests q
        LEFT JOIN Quest_Progress qp ON qp.Quest_ID = q.Quest_ID AND qp.Player_ID = %s
        ORDER BY q.Quest_ID
        """,
        (player_id,),
    )
    quests = [serialize_row(r) for r in cur.fetchall()]

    return {
        "player": player,
        "base_id": base_id,
        "plots": plots,
        "inventory": inventory,
        "builds": builds,
        "quests": quests,
        "server_time": now_utc().isoformat(sep=" ", timespec="seconds"),
    }
