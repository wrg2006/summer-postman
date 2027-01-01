extends RefCounted
## Use a new rendering target in the same World3D. No resize, desktop grab,
## HUD resampling or image enlargement. The player returns to the live camera.
static func capture(host:Node3D, source:Camera3D, clouds) -> Image:
	var base=host.get_viewport()
	var layer=SubViewport.new()
	layer.name="PhotoNegative"
	var landscape=base.get_visible_rect().size.aspect()>=1.
	layer.size=Vector2i(3840,2160) if landscape else Vector2i(2160,3840)
	layer.world_3d=base.world_3d
	layer.msaa_3d=base.msaa_3d
	layer.screen_space_aa=base.screen_space_aa
	layer.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	layer.gui_disable_input=true
	host.add_child(layer)
	var lens=Camera3D.new()
	layer.add_child(lens)
	lens.near=source.near
	lens.far=source.far
	lens.fov=source.fov
	lens.keep_aspect=source.keep_aspect
	lens.global_transform=source.global_transform
	lens.cull_mask=source.cull_mask
	lens.h_offset=source.h_offset
	lens.v_offset=source.v_offset
	lens.environment=source.environment
	lens.attributes=source.attributes
	lens.current=true
	clouds.capture_size=layer.size
	# Give soft shadows and temporal fog their own short accumulation history.
	for i in 9:
		await RenderingServer.frame_post_draw
	var image=layer.get_texture().get_image()
	clouds.capture_size=Vector2i.ZERO
	layer.render_target_update_mode=SubViewport.UPDATE_DISABLED
	layer.queue_free()
	return image
