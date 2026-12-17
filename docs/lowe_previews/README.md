# Legion Löwe · Tank Type

![Löwe in the Godot showcase](showcase.png)

Open [LoweTank.tscn](../../scenes/enemies/LoweTank.tscn) in Godot 4.8 and press **F6**. Drag with the left mouse button to orbit and scroll to zoom. For a useful close-up of the joints, press **2** and then **X** halfway through the stride. Press **R** to restore the tank.

| Key | Action | What to look for |
| --- | --- | --- |
| 1 | `idle` | 3.6 s loop with a small turret sweep and suspension movement |
| 2 | `walk` | One 1.8 s stride covering 1.12 m forward. FL, MR and RL support the first half, then FR, ML and RR take over. |
| 3 | `fire_cannon` | 0.34 m of barrel recoil with chassis rock and recovery |
| 4 | `turret_turn_check` | Repeating 80° sweep to each side. The yaw joint can rotate freely. |
| 5 | `death_slump` | 0.54 m chassis drop with the legs folding out. Holds the final pose. |
| X | Explode | Break the current pose into 46 rigid bodies |
| R | Reset | Reload the standalone scene |

[Tripod walk](march.png) · [Rear and turret](rear.png) · [Debris in flight](burst.png) · [Sculta quad](lowe_check_quad.png) · [Sculta perspective](lowe_check_iso.png)

## Proportions and parts

![Front, rear, right, left, top and underside of the final model](lowe_turnaround.png)

The hull and turret span 6.56 m along the forward axis before the gun overhang. The full model measures 12.16 m long, 7.01 m wide and 2.95 m tall in its rest pose. The supplied side and top drawings imply different proportions. The model follows the requested physical dimensions, so the side silhouette is longer and lower than the drawing. Coordinates are in metres with +Y up and −Z forward.

The [GLB](../../models/lowe/Lowe_TankType.glb) has 36,318 triangles, eight materials and one 29-bone skin. Each vertex follows a single joint at full weight. The [manifest](../../models/lowe/lowe_parts_manifest.json) lists six hull parts, seven turret parts, three gun parts and five pieces per leg. Masses are gameplay estimates. Local centres are bind-pose bounding box centres.

## Use in another scene

Instance the scene as a child. Only the standalone root adds the inspection stage, camera, interface and keyboard handling. The prefab starts in idle with two bone-mounted red lights. Enemy targeting, navigation and damage rules belong to the host game.

```gdscript
var tank = preload("res://scenes/enemies/LoweTank.tscn").instantiate()
add_child(tank)
tank.play_clip(&"fire_cannon")
# In the death handler, use a world-space blast origin.
var debris = tank.explode_into_parts(tank.global_position + Vector3.UP, 8.0)
```

The walk moves the root bone. The showcase transfers the completed stride to the actor before returning to idle. When embedding the scene, account for that displacement once in the movement controller.

[LoweDestruction.gd](../../scenes/enemies/LoweDestruction.gd) reconstructs each mesh's current world pose using its animated joint and inverse rest transform. Each temporary body has a convex collider, an outward impulse and spin. Debris uses layer 6 (value 32) and defaults to world layer 1 in `debris_mask`, avoiding mutual collisions. The default `debris_lifetime` is 12 seconds. The helper hides the original model and emits `exploded(chunks)`. A second call returns an empty array. The host can remove the hidden actor separately.

## Rebuild and verify

The checked-in [source folder](../../source/lowe) contains the generators, Sculta assembly and BoneDry descriptions. Run from the repository root with Python 3 and the native CLIs. Use a new or empty output directory.

```powershell
$env:PATH = 'E:\Sculta\bin;' + $env:PATH
python source/lowe/rebuild.py E:\Sculta\projects\lowe\rebuild01
```

1. [design.py](../../source/lowe/design.py) generates the Sculta commands. [Sculta 0.4.7](https://github.com/wrong-nebula/sculta/releases/tag/v0.4.7) evaluates the assembly in strict mode and renders the quad preview. The audit checks contact classes and connected hardware within each part.
2. [pack.py](../../source/lowe/pack.py) builds a mechanism from the CAD parts. [BoneDry 0.2.0](https://github.com/wrong-nebula/bonedry/releases/tag/v0.2.0) bakes five sets of actuator curves. In this build its rigid-part exports contained flat animated nodes with parent metadata and one animation per export. The Godot asset requires one skin shared by 46 meshes and five clips.
3. [bake.py](../../source/lowe/bake.py) reads the strokes. [export.py](../../source/lowe/export.py) converts them to local skeletal tracks, solves the six rigid leg chains against planted targets and packs a single glTF skin with 60 Hz keys. This uses the Python standard library. The build has no Blender or Hullyeah dependency.
4. To update the project, copy `lowe_rigged_animated.glb` as `models/lowe/Lowe_TankType.glb` and copy `lowe_parts_manifest.json` alongside it. Keep the existing import settings and [post-import script](../../models/lowe/LoweImport.gd). The script restores names that collide between meshes and bones, updates skin references and animation paths, and configures the loops. Animation optimization is disabled to keep planted feet stationary.
5. After import, run [LoweChecks.tscn](../../tests/LoweChecks.tscn) with F6 or run `godot --headless --path . res://tests/LoweChecks.tscn`. The process returns the number of failed checks.

## Measured results and limits

- A fresh local rebuild took 21.44 s from Sculta evaluation through final packing. The Sculta engine reported 130 ms for evaluation and the five BoneDry exports took 19.88 s together. These figures exclude design work, Godot import and screenshot generation.
- All 19 checks passed on Godot 4.8. The six rest tips were within 0.000001 m of the plane. At 60 Hz the walk had at least three supporting feet and less than 0.002 mm measured drift per planted tip. The maximum measured claw penetration was 0.45 mm or less during walking and 1.73 mm or less during collapse. These checks cover a flat floor.
- All 46 posed pieces detached and moved under physics. The test shortens their lifetime to one second and verifies cleanup.
- Sculta produced 684 closed solids. Lint reports 1,091 intersecting pairs at rest, including 823 within modules, 168 on shared bones and 100 across adjacent joints. The audit found no disconnected hardware or intersections between unrelated joints at rest. This check cannot rule out every overlap through arbitrary poses. Keep the individual shells for game use.
