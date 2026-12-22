extends SceneTree
## icon.png を描き直す: Godot --path . -s tools/make_icon.gd


func _init() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1024)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.size = Vector2(1024, 1024)
	var m := ShaderMaterial.new()
	m.shader = load("res://tools/icon.gdshader")
	m.set_shader_parameter("sky", load("res://assets/sky/sky_4k.hdr"))
	rect.material = m
	vp.add_child(rect)
	root.add_child(vp)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var err := vp.get_texture().get_image().save_png("res://icon.png")
	print("icon.png: ", error_string(err))
	quit()
