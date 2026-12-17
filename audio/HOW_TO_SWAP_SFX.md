# Replacing sound effects

1. Choose a clip you can redistribute and update [the credits](CREDITS.txt) with its author, link, license and modifications. Keep credits for sources still in use.
2. Export a **mono 48 kHz Ogg Vorbis** file. Edit to the event length below, fade both ends of a one-shot and crossfade the seam of a loop. The service latch seats near the end of the 1.35 s service interval.
3. For a similar balance, target −18 to −14 LUFS integrated and verify a true peak of −3 dBTP or lower **after encoding**. The current set rolls off the top around 7.3 kHz on loops and 8.5 kHz on one-shots. Check each loop at several playback speeds.
4. Overwrite the exact file under `res://audio/sfx/` and retain its adjacent `.ogg.import` file. Allow Godot to reimport. If a sidecar has been lost, set **Loop** in the Import dock as shown below with a start offset of zero. Restart the running scene to refresh preloaded streams. No script changes are needed.
5. Test in both camera modes. Adjust overall loudness using `MechanicalAudio.gain_db` on the mech. The default is −9 dB. One-shots vary in pitch by ±6%.

| File | Event | Seconds | Loop | Source numbers |
| --- | --- | ---: | :---: | --- |
| `step_steel.ogg` | Metal and concrete footfall | 0.77 | No | 3, 8 |
| `step_sand.ogg` | Sand footfall | 0.87 | No | 3, 11 |
| `blast.ogg` | Muzzle blast | 2.38 | No | 2, 6, 3 |
| `impact.ogg` | Surface impact | 2.73 | No | 6, 2 |
| `recoil.ogg` | Breech and recoil | 0.78 | No | 9, 7, 3 |
| `armor.ogg` | Ragdoll impact | 1.15 | No | 3, 8, 4 |
| `lock.ogg` | Foot lock | 1.15 | No | 3, 8, 9 |
| `boost.ogg` | Jump and boost | 1.32 | No | 10, 6, 13 |
| `dash.ogg` | Drift surge | 1.06 | No | 10, 2, 13 |
| `launch.ogg` | Harpoon release | 0.87 | No | 13, 9, 10 |
| `dock.ogg` | Wire docking and fresh magazine seating | 0.63 | No | 7, 9 |
| `embed.ogg` | Hook impact | 0.81 | No | 3, 8, 4 |
| `servo.ogg` | Locomotion servo | 2.45 | Yes | 13, 10 |
| `winch.ogg` | Grapple cable reel | 1.64 | Yes | 12, 10 |
| `slide_metal.ogg` | Drift on hard ground | 2.46 | Yes | 5, 10, 11 |
| `slide_sand.ogg` | Sand drift | 1.56 | Yes | 11, 10 |
| `hydraulics.ogg` | Recovery hydraulics | 2.59 | Yes | 13, 12 |
| `casing.ogg` | First casing bounce | 0.67 | No | 4 |
| `mag_drop.ogg` | Empty magazine impact | 1.07 | No | 7, 3, 8 |
| `dry.ogg` | Empty trigger | 0.49 | No | 7, 9 |
| `resupply.ogg` | Depot service latch | 1.33 | No | 13, 8, 9 |
| `kick.ogg` | Paired kick | 0.78 | No | 3, 13, 10 |
| `optics.ogg` | Visor engagement | 0.62 | No | 1, 7 |
