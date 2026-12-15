# XM2 Traversal Lab

Open the project in Steam Godot 4.8 and press **F5** to run `TestArena.tscn`. The bridge is straight ahead of spawn. The original course includes the slats, mounds, hurdles, narrow lane, 15°, 25° and 35° inclines and the wall loop.

To find **East Proving Ground**, back up from spawn toward the near end of the loop, then follow the floor arrows to the right through the cyan gate. The entrance crosses X = 44 at Z ≈ 29. Turn left off the access road at a numbered lane.

| Lane | What to try |
| --- | --- |
| 06 · Sand | Run over the dunes to see the suspension and dust puffs. |
| 07 · Drift | Hold Shift, then hold Left Ctrl and steer around either painted circle. |
| 08 · Launch | Sprint up the blue curve. Jump near the upper third, pitch the belly toward the overhang and let three feet find the surface. Press X to secure all four feet. |
| 09 · Range | Climb onto the deck. Use B to see the optics and the four reactive game props at 50, 100, 150 and 200 m. |

## Controls

| Input | Action |
| --- | --- |
| WASD · Q / E | Move and strafe relative to the chassis · Turn left / right |
| Mouse | Steer and pitch on the ground. In flight, X rolls with a little yaw and Y pitches through full rotations. |
| Shift · Left Ctrl | Hold to sprint · Hold while moving to drift |
| T | Send both wire anchors toward the center of the active camera. Tap again to recall them and coast. |
| Space | Boost out of a pull, or jump after a short crouch while grounded. Releases anchors and preserves running momentum. |
| X | Toggle foot lock. Wait for all four feet to seat. Translation and turning stop while pitch stays available. |
| R / F · K | Raise / lower ride height · Toggle ragdoll and recovery |
| B · Hold C | Toggle first-person optics · Orbit the third-person camera independently |
| Wheel | Adjust chase distance or move through 1×, 2×, 4×, 8×, 15× and 30× in first person. |
| Right click | Toggle between 1× and the last magnification in first person. The initial setting is 6×. |
| Left click | Trigger the in-game shot while the pointer is captured and free look is off. The counter starts at 14/20 and reloads automatically at zero. |
| Esc · Click · F8 | Release pointer · Recapture pointer · Stop the editor run |

## Trying the wire anchors

In lane 08, use **B** and aim at the blue wall below the overhang or at its underside. Press **T**. The bottom-left HUD shows each wire's state and tension. The foot lock indicator is at the top. Both nozzles need a clear path to the same surface. A miss leaves both heads docked.

When both heads land, the winch releases foot lock and turns the chassis toward the contacted surface. At least three feet need support for a catch. Otherwise the mech returns to free flight. **Space** during a pull adds lift while keeping lateral momentum. **T** also cancels a launch before the heads reach the surface.

## Inspector defaults

Select the nodes in `JuggernautMech.tscn` to persist changes. Use the **Remote** tree for temporary adjustments during a run. The controller registers missing input bindings at startup.

| Node | Setting | Defaults |
| --- | --- | --- |
| JuggernautController | Speed | `walk_speed` 11.0 m/s, `sprint_speed` 16.67 m/s, `jump_force` 12.6 m/s, `acceleration` 24.0 m/s², `braking` 32.0 m/s² |
| JuggernautController | Drift | `drift_grip` 0.40, `drift_bank` 10.0° |
| JuggernautController | Ground contact | `adhesion_force` 36.0 m/s², `cling_range` 0.45 m, `max_step_up` 0.56 m, `max_transition_angle` 42.0° |
| JuggernautController | Air steering | `air_sensitivity` 0.008 rad/px, `air_yaw_mix` 0.12, `air_control` 24.0 m/s² |
| JuggernautController | Launch and catch | `launch_push` 2.4 m/s, `wall_jump_push` 9.6 m/s, `max_grab_fall_speed` 12.0 m/s, `grab_range` 1.15 m |
| JuggernautController | Stance | `min_ride_height` 0.65 m, `max_ride_height` 1.23 m, `low_stance_speed` 1.22, `high_stance_speed` 0.72, `stance_height_ratio` 0.5, `crouch_collider_lift` 0.075 m |
| JuggernautController | Suspension | `load_shift` 0.065 m, `edge_torque` 1.0, `spring_stiffness` 196.0, `spring_damping` 1.0 |
| JuggernautController | Optics | `base_fov` 75.0°, `zoom_response` 14.0 |
| GrappleSystem | Winch | `max_grapple_range` 75 m, `grapple_pull_speed` 32 m/s, `grapple_pull_force` 92 m/s² |
| GrappleSystem | Cable | `rope_segments` 22 particles per side including both endpoints, `rope_slack_gravity` 13.5 m/s² |
| Legs | Stride | `step_distance` 0.62 m, `step_height` 0.46 m, `max_leg_reach` 2.85 m, `step_clearance` 0.14 m, `step_smoothness` 0.095 s |
| Legs | Clearance and foot placement | `leg_clearance_radius` 0.146 m, `crawl_threshold` 0.55, `turn_trigger` 20.0°, `min_stance_scale` 0.55, `wall_margin` 0.245 m, `tuck_rate` 13.0 |
| RangeEffects | Game effects | `cooldown` 0.45 s, `reload_time` 2.4 s, `effect_speed` 160.0 m/s, `effect_drop` 4.5 m/s², `prop_impulse` 17.0 |
| TraversalFX | Contact effects | `trail_lifetime` 0.68 s, `trail_width` 0.092 m, `spark_interval` 0.065 s |

Top speed is 16.67 m/s on level ground at normal ride height. The HUD uses the full velocity vector, so jumps and quick elevation changes can briefly read above 60 km/h. The controller shortens strides in narrow passages and brakes for high steps and steep climbs. The climb target is 4.35 m/s. The `max_grab_fall_speed` value sets the impact speed at which catch compression reaches its maximum.

## Rig and course

The GLB contains 43 rigidly skinned pieces and 92 joints. The six additions are the left and right housing, spool and hook head, each with a separate joint under `COG_Chassis`. They add no physics bodies. The Blender source lives in `source/`, which Godot skips during import. During play, the controller drives the body suspension, leg IK, piston pairs and upper assembly. Planted feet follow the supporting surface in world space. A fast gait alternates diagonal pairs and exposed climbs use three-foot support. Foot probes check reach before each transfer. Unsupported edges and excessive stride or stance settings can still take a foot beyond its mechanical reach.

The simulation uses layer 1 for the world, layer 2 for the chassis, layer 3 for the 12 powered limb bodies and the ragdoll, and layer 4 for the range props. K switches between powered movement and the physical bones. Recovery takes about 0.94 seconds.

Local +Y is up and −Z is forward. `arena/Course.tscn` contains the original course. The `CombatDriftShowcase` node in `TestArena.tscn` builds the east wing from `scripts/ShowcaseWing.gd` and opens two curb sections at the gate. The arena grid, heat effects and optical overlay use the three shaders in `res://shaders/`.
