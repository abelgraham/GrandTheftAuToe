class_name PedAtlas
extends RefCounted
## Contract between the skinned-ped mesh generator (PedMesh), the texture painter (PedPaint) and the rig driver.
## One 512x512 texture per outfit. All meshes of one ped share it. UV (0,0) is the top-left of the image.
## Body parts wrap their panel: u runs around the part (front panel first), v runs from the top of the part downwards.

const SIZE := 512

## Panels are Rect2i(x, y, w, h) in pixels. "front" is the part's -Z side (the way a ped faces).
const HEAD := Rect2i(0, 0, 256, 128)        ## 4 panels of 64 px: left 0..64, FRONT 64..128 (the face), right 128..192, back 192..256
const HEAD_TOP := Rect2i(256, 0, 64, 64)    ## crown disc
const NECK := Rect2i(320, 0, 64, 64)
const TORSO := Rect2i(0, 128, 256, 160)     ## chest+waist+hips: front 0..96, right 96..128, back 128..224, left 224..256
const ARM := Rect2i(256, 128, 128, 160)     ## sleeve + forearm + cuff, one arm (mirrored for the other): front 0..32, outer 32..64, back 64..96, inner 96..128
const LEG := Rect2i(384, 128, 128, 160)     ## thigh + calf + hem, one leg (mirrored): same four panels of 32 px
const HAND := Rect2i(0, 288, 64, 64)
const SHOE := Rect2i(64, 288, 64, 64)       ## upper 0..32 wide x full, sole below handled by uv
const HAIR := Rect2i(128, 288, 128, 64)
const DECAL := Rect2i(0, 352, 512, 160)    ## free area: logos, plaid swatches, name tags, pocket flaps, zippers

## Skeleton: bone names (parent in brackets). The rest pose is a relaxed T-less A-pose with arms slightly out.
const BONES := ["Hips", "Spine", "Chest", "Neck", "Head",
	"UpperArm_L", "LowerArm_L", "Hand_L", "UpperArm_R", "LowerArm_R", "Hand_R",
	"UpperLeg_L", "LowerLeg_L", "Foot_L", "UpperLeg_R", "LowerLeg_R", "Foot_R"]
const PARENT := {"Spine": "Hips", "Chest": "Spine", "Neck": "Chest", "Head": "Neck",
	"UpperArm_L": "Chest", "LowerArm_L": "UpperArm_L", "Hand_L": "LowerArm_L",
	"UpperArm_R": "Chest", "LowerArm_R": "UpperArm_R", "Hand_R": "LowerArm_R",
	"UpperLeg_L": "Hips", "LowerLeg_L": "UpperLeg_L", "Foot_L": "LowerLeg_L",
	"UpperLeg_R": "Hips", "LowerLeg_R": "UpperLeg_R", "Foot_R": "LowerLeg_R"}

## Existing rigid-part keys of CharacterBuilder (model meta "parts") -> the bone that now follows that pivot's rotation.
## The old pivot Node3D tree stays as the (invisible) animation source so animate(), aiming, seat_pose, apply_weight,
## weapon attachment keep working; a SkeletonDriver copies each pivot's local rotation onto its bone every frame.
const PART_TO_BONE := {"armR": "UpperArm_R", "elbowR": "LowerArm_R", "armL": "UpperArm_L", "elbowL": "LowerArm_L",
	"legR": "UpperLeg_R", "kneeR": "LowerLeg_R", "legL": "UpperLeg_L", "kneeL": "LowerLeg_L",
	"head": "Head", "torso": "Chest", "hips": "Hips"}
