@tool
extends EditorScenePostImport
## Godot disambiguates same-named GLB joints and meshes with a numeric
## suffix. Restore the CAD names once on import, including all references.

func _post_import(scene: Node) -> Object:
    var rig := scene.get_node("Skeleton3D") as Skeleton3D
    var player := scene.get_node("AnimationPlayer") as AnimationPlayer
    var names := {}
    for i in rig.get_bone_count():
        var old := String(rig.get_bone_name(i))
        var bare := old.trim_suffix("_2")
        if old != bare and rig.has_node(bare):
            names[old] = bare
            rig.set_bone_name(i, bare)
    for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
        var skin := part.skin
        for i in skin.get_bind_count():
            var link := String(skin.get_bind_name(i))
            if names.has(link):
                skin.set_bind_name(i, names[link])
        # Skinned vertices are stored at bind locations, including the barrel.
        # Keep moving tips visible even when the original AABB is offscreen.
        part.extra_cull_margin = 11.0
    rig.name = "Rig_Lowe"
    for clip in player.get_animation_list():
        var anim := player.get_animation(clip)
        if clip in ["idle", "turret_turn_check"]:
            anim.loop_mode = Animation.LOOP_LINEAR
        for i in anim.get_track_count():
            var path := anim.track_get_path(i)
            if path.get_name(0) == &"Skeleton3D":
                var bone := String(path.get_subname(0))
                anim.track_set_path(i, NodePath("Rig_Lowe:" + names.get(bone, bone)))
    return scene
