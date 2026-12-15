# XM2 Traversal Lab

Open the project through Steam Godot 4.8 and press **F5**. The main scene is `TestArena.tscn`. The bridge is straight ahead. The ripples and mounds are on the left. The hurdles and the sky-blue gap course are on the right. The slopes past the first set of obstacles are marked 15°, 25° and 35°.

| Control | Action |
| --- | --- |
| WASD | Move relative to the camera. The hull turns to follow travel. |
| Shift | Hold to sprint with longer, quicker steps and a lower stance. |
| Space | Crouch for 0.12 s, then jump. For the gap course, sprint and press just before the yellow edge marks. |
| K / R | Cut power into ragdoll / recover into stance. |
| Mouse / wheel | Orbit / zoom. Esc releases the pointer. Left click captures it again. |
| F8 | Stop the editor run. |

## Tuning

In the running game, switch the scene tree to **Remote** and select the nodes below. For changes that persist after stopping, apply the same values to the local scene in `JuggernautMech.tscn`.

| Node | Parameter | Default | Effect |
| --- | --- | ---: | --- |
| JuggernautController | walk_speed | 3.15 | Target speed in m/s |
| JuggernautController | sprint_speed | 6.25 | Sprint speed in m/s |
| JuggernautController | jump_force | 8.2 | Vertical takeoff velocity in m/s |
| JuggernautController | chassis_mass_feel | 1.10 | Increasing this slows acceleration and suspension response |
| JuggernautController | suspension_stiffness | 191 | Higher values return the body to ride height faster |
| JuggernautController | suspension_damping | 19 | Higher values reduce rebound |
| JuggernautController/Legs | step_distance | 0.62 | Base error threshold for a new step, in metres |
| JuggernautController/Legs | step_height | 0.31 | Base swing height in metres |

## Rig and course

The GLB retains 37 rigidly skinned pieces and 86 joints. Its animation library contains Idle and Walk. Live movement uses procedural IK and keeps the top assembly fixed relative to the hull. The PBR materials use the original palette, metallic and roughness values, emission and vertex tinting to approximate Blender's procedural finish.

The powered controller is kinematic. It uses spring-damper suspension and four ground probes, with an analytical leg solve and tracking piston pairs. The collapse uses 18 PhysicalBone3D bodies totalling 10,180 kg. Those nodes are built under the imported skeleton at runtime, so inspect them in the Remote scene tree. Recovery takes about 0.94 seconds.

The course uses layer 1, the character layer 2, and the ragdoll layer 4. Local scene +Y is up and −Z is forward. `arena/Course.tscn` contains the editable course geometry.

The tested defaults keep the feet in reach on the supplied course. Large strides, extreme inspector values or unsupported edges can exceed the physical leg lengths. In that case the solver caps reach to keep the mechanical links rigid.

