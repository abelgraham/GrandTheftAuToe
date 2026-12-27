class_name GameConfig
extends RefCounted
## Central place for the title, fictional names, tuning values and map locations.
## Edit values here; controllers read them and contain no magic numbers.

const TITLE := "St. Cloud: Aaron & Oz"  # temporary title, change freely
const SUBTITLE := "A satirical crime comedy. All characters and events are fictional."
const SAVE_VERSION := 1

const PLAYER_NAME := "Aaron"
const DOG_NAME := "Oz"
const FRIEND_NAME := "Johnny"
const STATION_CALL := "WHMH-FM"
const STATION_BRAND := "Rockin' 101"
const STATION_FREQ := "101.7"
const STATION_NAME := "WHMH-FM 101.7 Rockin' 101"


## One-line radio display used by the HUD and the car dashboard.
static func radio_line() -> String:
	return "%s  |  %s  %s MHz" % [STATION_BRAND, STATION_CALL, STATION_FREQ]

# Set by the title menu: "new" or "continue".
static var start_mode := "new"
# Live radio connects on vehicle entry unless disabled (headless runs and ROCKIN101_RADIO=off stay silent).
static var radio_force: int = -1  # tests: 1 = on, 0 = off


static func radio_autostart() -> bool:
	if radio_force >= 0:
		return radio_force == 1
	if OS.get_environment("ROCKIN101_RADIO").to_lower() == "off":
		return false
	return DisplayServer.get_name() != "headless"

# ---------------------------------------------------------------- economy
const START_CASH := 40
const PAYMENT_DUE := 300
const FUND_GOAL := 1500        # Johnny's chair: optional side quest
const SHOW_GOAL := 200         # main goal: Steel Toe Morning Show earnings
const ENVELOPE_CASH := 450
const MISSION_REWARD := 100
const QUICK_CONTRIBUTION := 100
const ARREST_PENALTY_PCT := 0.25
const ARREST_PENALTY_MIN := 20
const JOB_PAYOUT_MIN := 120
const JOB_PAYOUT_MAX := 220

# ----------------------------------------------------------------- player
const WALK_SPEED := 4.5
const SPRINT_SPEED := 8.0
const JUMP_VELOCITY := 5.4
const GROUND_ACCEL := 46.0      # speeding up on the ground
const GROUND_DECEL := 62.0      # stopping is snappier than starting
const AIR_ACCEL := 14.0         # reduced but present air control
const GRAVITY := 20.0
const COYOTE_TIME := 0.12       # jump still allowed this long after leaving a ledge
const JUMP_BUFFER := 0.12       # jump pressed just before landing still counts
const TURN_RESPONSE := 16.0     # how fast the model turns toward movement
const MOUSE_SENS := 0.0025
const CAM_FOLLOW := 12.0
const CAM_LOOK_SMOOTH := 40.0   # mouse look smoothing; high = near raw
const MOVED_DISTANCE_GOAL := 10.0
const LOOKED_RADIANS_GOAL := 2.5

# ------------------------------------------------------------------ cars
# Arcade handling (meters, seconds). Speeds in m/s: 34 m/s is about 122 km/h.
const CAR := {
	"max_speed": 34.0,
	"reverse_speed": 10.0,
	"accel": 20.0,         # launch acceleration, tapers toward max_speed
	"reverse_accel": 9.0,
	"brake": 40.0,
	"drag": 2.0,           # coasting deceleration
	"turn_rate": 2.3,      # rad/s at low speed
	"high_speed_turn": 0.35,  # fraction of turn_rate kept at max speed
	"steer_attack": 6.0,   # steering input speed (per second)
	"steer_release": 9.0,  # returning to centre is quicker
}
const POLICE_CAR_SPEED_BASE := 26.0
const POLICE_CAR_SPEED_PER_HEAT := 2.2
const TRAFFIC_SPEED := 12.0
const EXIT_MAX_SPEED := 6.0
const ENTER_RANGE := 1.8  # distance from car body edge

# ------------------------------------------------------------------- Oz
const DOG_WALK_SPEED := 4.2
const DOG_RUN_SPEED := 7.5
const DOG_FOLLOW_DISTANCE := 3.0
const DOG_TELEPORT_DISTANCE := 45.0
const DOG_BOARD_RANGE := 18.0
const DOG_DISTRACT_RANGE := 30.0
const DOG_STUCK_SECONDS := 3.0
const DISTRACT_DURATION := 12.0

# ----------------------------------------------------------------- police
const MAX_HEAT := 6
const WITNESS_RANGE := 25.0
const WITNESS_REPORT_DELAY := 2.0
const COP_SIGHT_RANGE := 45.0
const COP_SIGHT_RANGE_NIGHT_FACTOR := 1.0
const PURSUIT_LOST_AFTER := 1.5      # seconds without sight before SEARCH
const HIDE_TIME_TO_CLEAR := [0.0, 14.0, 20.0, 28.0, 36.0, 44.0, 52.0]  # indexed by heat
const PURSUIT_ESCALATION_TIME := 45.0  # continuous sight raises heat
const MAX_CARS := [0, 1, 2, 3, 4, 4, 5]   # driven units only; parked cruisers/roadblocks do not count
const MAX_OFFICERS := [0, 1, 2, 3, 4, 5, 6]
const POLICE_SPEED_STEPS := [0.0, 1.0, 2.0, 3.2, 3.5, 3.8, 4.2]  # x POLICE_CAR_SPEED_PER_HEAT
const SPAWN_INTERVALS := [3.0, 3.0, 3.0, 2.5, 2.5, 2.0, 1.5]
const SEARCH_RADIUS := [0.0, 30.0, 40.0, 55.0, 70.0, 85.0, 100.0]  # minimap circle; police search inside it
const SEARCH_GAP := [1.0, 1.0, 1.0, 0.85, 0.7, 0.55, 0.35]  # multiplies the pause between search moves
const LEVEL_POINTS := [0.0, 1.0, 3.0, 6.0, 10.0, 15.0, 21.0]  # crime points needed per star
const MAX_PARKED_CRUISERS := 4
const ROADBLOCK_HEAT := 4
const ROADBLOCK_INTERVAL := 25.0
const ARMED_HEAT := 1       # officers carry cork sidearms from the first star
const RAM_HEAT := 3
const AIR_HEAT := 5         # helicopter
const RAMPAGE_WINDOW := 90.0
const ARREST_FINE_PER_STAR := 0.25  # extra share of the base fine per star above 1
const UNIT_SPAWN_INTERVAL := 3.0
const UNIT_MIN_SPAWN_DISTANCE := 70.0
const UNIT_DESPAWN_DISTANCE := 150.0
const OFFICER_SPEED := 5.6
const ARREST_TIME_FOOT := 1.3
const ARREST_TIME_CAR := 2.5
const ARREST_RANGE_FOOT := 1.9
const ARREST_RANGE_CAR := 6.0
const HEAT_COOLDOWN := 8.0  # minimum seconds between heat increases
const OFFICER_HP := 95.0
const OFFICER_STAGGER_TIME := 0.6
const OFFICER_DOWN_TIME := 9.0           # knocked-down officers lie still this long, then get up
const OFFICER_DISTRACT_TIME := 6.0       # an officer chases Oz's lure this long, then resumes the chase
const OFFICER_DISTRACT_COOLDOWN := 10.0  # the same officer cannot be distracted again right away
const OFFICER_LURE_DISTANCE := 14.0

# What each crime is and how much heat it carries when reported.
## heat = stars the first report sets at once; points accumulate toward LEVEL_POINTS;
## cap = the most this kind of crime can push the level to (mischief stays 1-2).
const CRIMES := {
	"car_theft": {"label": "Car theft", "heat": 1, "points": 1.0, "cap": 2},
	"robbery": {"label": "Robbery", "heat": 1, "points": 2.0, "cap": 3},
	"bank_robbery": {"label": "Bank robbery", "heat": 3, "points": 6.0, "cap": 5},
	"theft_job": {"label": "Petty theft", "heat": 1, "points": 1.0, "cap": 2},
	"assault": {"label": "Assault", "heat": 1, "points": 1.0, "cap": 2, "violent": true},
	"hit_and_run": {"label": "Hit and run", "heat": 1, "points": 1.0, "cap": 2, "violent": true},
	"gunfire": {"label": "Gunfire", "heat": 1, "points": 1.5, "cap": 3, "violent": true},
	"assault_officer": {"label": "Assaulting an officer", "heat": 1, "points": 2.0, "cap": 4, "violent": true},
	"officer_down": {"label": "Officer down", "heat": 2, "points": 3.0, "cap": 6, "violent": true},
	"carjacking": {"label": "Carjacking", "heat": 1, "points": 1.5, "cap": 3},
	"police_car_theft": {"label": "Stealing a police car", "heat": 1, "points": 2.0, "cap": 4},
	"airport_trespass": {"label": "Trespassing on an airfield", "heat": 2, "points": 3.0, "cap": 3},
	"msp_trespass": {"label": "Breaching MSP security", "heat": 3, "points": 6.0, "cap": 4},
	"aircraft_theft": {"label": "Stealing an aircraft", "heat": 3, "points": 6.0, "cap": 4},
	"msp_aircraft_theft": {"label": "Hijacking at MSP", "heat": 4, "points": 9.0, "cap": 5},
}

# ------------------------------------------------------------------ world
const LOC := {
	"start": Vector3(-30, 0.1, -6.5),
	"station_door": Vector3(-30, 0, -9.8),
	"oz_wander": Vector3(-18, 0, -6.5),
	"sedan_home": Vector3(-42, 0.05, -3.0),
	"pawn_approach": Vector3(-38, 0, 5.5),
	"pawn_door": Vector3(-30, 0, 7.5),
	"lookout": Vector3(-44, 0, 9.5),
	"lure": Vector3(-52, 0, 19),
	"envelope": Vector3(-43, 0, 13.5),
	"doris": Vector3(-48, 0, 5.8),
	"johnny_door": Vector3(28.5, 0, 7.0),
	"johnny_home": Vector3(31.5, 0, 6.2),
	"cold_vendor": Vector3(169.0, 0, -23.5),   # Sauk Rapids pavilion (TownLayout.THE_CLEARING + 6.5 m south)
	"rockville_coop": TownLayout.ROCKVILLE_COOP_DOOR,   # outside the Co-op door on Main Street (Rockville)
	"garage_fence": Vector3(30, 0, -8.0),
	"safehouse": Vector3(30, 0.1, -6.5),
	"aaron_home": Vector3(-50, 0, -12.5),   # outside Aaron's front door
}

## Interaction points 1.5 m outside the front doors in WorldBuilder.
const JOB_SPOTS := [
	{"name": "snowblower", "label": "Snowblower (laundromat door)", "pos": Vector3(16, 0, 29.5)},
	{"name": "ice_auger", "label": "Ice auger (Bait & Tackle door)", "pos": Vector3(15, 0, -29.5)},
	{"name": "bingo_urn", "label": "Bingo prize urn (Lutheran Bingo Nite door)", "pos": Vector3(44, 0, -30.5)},
]
const JOB_HOLD_SECONDS := 3.0

# Weight gag: 0 = Aaron as built, 1 = the maximum silly. Food adds, walking and running burns.
const WEIGHT_MAX := 1.0
const WEIGHT_BURN_PER_METER := 0.00012    # about 8 km on foot to work off a whole 1.0
const WEIGHT_WIDTH := 0.55                # torso widening at weight 1
const WEIGHT_DEPTH := 0.8                 # belly depth at weight 1
const WEIGHT_TIERS := [0.15, 0.4, 0.7]    # remarks and NPC lines change at these
const EAT_SECONDS := 2.4

# Shop robberies: a till holds at most TILL_CAP, empties when robbed and refills slowly, so
# coming back later is worth something but never unlimited money.
const TILL_CAP := 140
const TILL_REFILL_SECONDS := 300.0
const ROBBERY_INTIMIDATE_SECONDS := 1.2
const ROBBERY_SCARED_SECONDS := 14.0

## Enterable buildings. The interior is a separate room built far outside the district; the
## door spot is 1.4 m outside the storefront. Facing -Z is "away from the shop" at this door.
const BUILDINGS := {
	"gun_store": {"name": "Walleye Arms", "kind": "guns", "door": Vector3(-34, 0, 34.6), "origin": Vector3(300, 0, -300), "inside": Vector3(0, 0.1, 3.3)},
	"curd_shop": {"name": "Cheese Curd Emporium", "kind": "food", "door": Vector3(-13, 0, 15.6), "origin": Vector3(340, 0, -300), "inside": Vector3(0, 0.1, 3.3)},
	"diner": {"name": "Hotdish Hut", "kind": "food", "door": Vector3(-14, 0, -26.6), "origin": Vector3(380, 0, -300), "inside": Vector3(0, 0.1, 3.3), "out": Vector3(0, 0, 1)},
}

static func loc(key: String) -> Vector3:
	return LOC.get(key, Vector3.ZERO)


const CONTROLS_TEXT := """MOVE  W A S D        SPRINT  Shift        JUMP  Space
LOOK  Mouse          INTERACT / ENTER / EXIT CAR  E (hold for some)
CALL OZ  Q           OZ STAY / FOLLOW  Z          OZ DISTRACT  F (on foot)
DRIVE  W/S gas-brake-reverse, A/D steer, Space handbrake
UNSTICK CAR  R (while driving)     ASK JOHNNY FOR WORK  J (after the first job)
PAUSE  Esc
FIGHT  Left mouse / X attack   Hold Tab weapon wheel (Fists always)   Esc or right mouse cancels
CAR RADIO  Rockin' 101 WHMH-FM 101.7:  T on/off   , . tune   - = volume"""
