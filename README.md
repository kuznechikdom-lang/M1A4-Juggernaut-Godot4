# XM2 Traversal Lab

Open the project in Steam Godot 4.8 and press **F5** to run `TestArena.tscn`. The bridge is straight ahead of spawn. The original course includes the slats, mounds, hurdles, narrow lane, 15°, 25° and 35° inclines and the wall loop.

To find **East Proving Ground**, back up from spawn toward the near end of the loop, then follow the floor arrows to the right through the cyan gate. The entrance crosses X = 44 at Z ≈ 29. Turn left off the access road at a numbered lane.

| Lane | What to try |
| --- | --- |
| 06 · Sand | Run over the dunes to see the suspension and dust puffs. |
| 07 · Drift | Sprint along a painted arc. Hold Left Ctrl above 7.5 m/s and carve a turn with A/D or mouse yaw. |
| 08 · Launch | Sprint up the blue curve. Jump near the upper third, pitch the belly toward the overhang and let three feet find the surface. Press X to secure all four feet. |
| 09 · Range | Climb onto the deck. Use B to see the optics and the four reactive game props at 50, 100, 150 and 200 m. |

## Controls

| Input | Action |
| --- | --- |
| WASD · Q / E | Move and strafe relative to the chassis · Turn left / right |
| Mouse | Steer and pitch on the ground. In flight, X rolls with a little yaw and Y pitches through full rotations. |
| Shift · Left Ctrl | Hold to sprint · Coast on momentum, slide down a wall or release a ceiling |
| T | Send both wire anchors toward the center of the active camera. Tap again to recall them and coast. |
| Space | Boost out of a pull, or jump after a short crouch while grounded. Releases anchors and preserves running momentum. |
| X | Toggle foot lock. Wait for all four feet to seat. Translation and turning stop while pitch stays available. |
| R / F · K | Raise / lower ride height · Cut power to test automatic recovery |
| B · Hold C | Toggle first-person optics · Orbit the third-person camera independently |
| Wheel | Adjust chase distance or move through 1×, 2×, 4×, 8×, 15× and 30× in first person. |
| Right click | Toggle between 1× and the last magnification in first person. The initial setting is 6×. |
| Left click | Trigger the in-game shot while the pointer is captured and free look is off. The counter starts at 14/20 and reloads automatically at zero. |
| Esc · Click · F8 | Release pointer · Recapture pointer · Stop the editor run |

## Trying the wire anchors

In lane 08, use **B** and aim at the blue wall below the overhang or at its underside. Press **T**. The bottom-left HUD shows each wire's state and tension. The foot lock indicator is at the top. Both nozzles need a clear path to the same surface. A miss leaves both heads docked.

When both heads land, the winch releases foot lock and turns the chassis toward the contacted surface. At least three feet need support for a catch. Otherwise the mech returns to free flight. **Space** during a pull adds lift while keeping lateral momentum. **T** also cancels a launch before the heads reach the surface.

## Sliding and getting back up

While sliding, W/S have no effect on propulsion. Projected gravity carries the mech downhill and slows it uphill. On level asphalt a full-speed slide lasts about 2.55 s. After automatic exit, release Left Ctrl to rearm. The coefficient uses the material under the belly, while each foot selects its own trail from the contact body's `surface_type` metadata or group.

| Material | Friction multiplier | Contact effect |
| --- | --- | --- |
| Asphalt, concrete | 1.00 | Amber scrape, sparks and smoke |
| Sand, dirt | 1.28 | Dust and a 3.6 s furrow |
| Metal, untagged | 0.86 | White sparks and blue-to-amber tracks |

In first person, sprinting above 45 km/h or drifting adds peripheral blur and sensor vibration. The lens widens by up to 5° at 1×. The effect tapers with magnification. On a wall, Left Ctrl cuts climbing power and allows a controlled descent. Releasing a ceiling with Left Ctrl lets the mech fall. Space still provides a powered jump.

An unsupported side or back impact, or a hard angled landing, transfers motion to the physical bones. A secure three-foot wall or ceiling catch remains valid. Once the mech settles it braces, pushes against the ground, then blends back into IK after the hull is upright and all four feet have support. Recovery can take longer on uneven ground. K starts a fall and recovery proceeds automatically.

## Inspector defaults

Select the nodes in `JuggernautMech.tscn` to persist changes. Use the **Remote** tree for temporary adjustments during a run. The controller registers missing input bindings at startup.

| Node | Setting | Defaults |
| --- | --- | --- |
| JuggernautController | Speed | `walk_speed` 11.0 m/s, `sprint_speed` 16.67 m/s, `jump_force` 12.6 m/s, `acceleration` 24.0 m/s², `braking` 32.0 m/s² |
| JuggernautController | Drift | `min_drift_entry_speed` 7.5 m/s, `min_drift_exit_speed` 3.5 m/s, `max_drift_steer_rate` 0.92 rad/s, `drift_friction` 0.235, `wall_slide_drag` 2.8/s, `drift_bank` 10° |
| Collapse | Impact and recovery | `crash_speed` 8 m/s, `settle_speed` 0.35 m/s, `settle_time` 0.9 s, `blend_time` 0.45 s |
| MechanicalAudio | Spatial effects | `gain_db` −9 dB, up to 24 simultaneous one-shots and five independent loops |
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

World geometry uses layer 1, the chassis layer 2, the 12 powered limb bodies layer 3 and range props layer 4. During a fall, 20 physical bodies on layer 5 take over. Their mask includes the world, props and other physical limbs. Connected hinge pairs and the fixed rail mount are excluded to avoid pinching at shared joints. The Jolt settings apply project-wide, with 24 velocity iterations, 16 position iterations, 3 mm penetration slop and a 0.035 continuous collision penetration fraction.

Local +Y is up and −Z is forward. `arena/Course.tscn` contains the original course. The `CombatDriftShowcase` node in `TestArena.tscn` builds the east wing from `scripts/ShowcaseWing.gd` and opens two curb sections at the gate. The arena grid, heat effects and optical overlay use the three shaders in `res://shaders/`.

## Sound and verification

The 16 mono 48 kHz WAV files under `audio/sfx/` are original synthesized effects. Run `python tools/synthesize_sfx.py` with NumPy installed to regenerate them. Keep the adjacent import settings so the servo, winch, hydraulic and two slide beds loop. The other 11 effects play once at their event positions. There is no music track.

Open `tests/RecoveryDrops.tscn` in Godot 4.8 and press **F6** to run four concurrent 5 m drops. For a second run from 7.1 m use `godot --path . res://tests/RecoveryDrops.tscn -- --high-drop`. The test monitors state transitions, collision ownership, mesh support vertices after skeleton modifiers, a 1 mm penetration tolerance, and 24 consecutive stable physics ticks after the IK handoff. It exits with a nonzero status on failure.
