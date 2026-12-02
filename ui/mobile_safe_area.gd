class_name MobileSafeArea
extends RefCounted

const BASE := Vector2(640,360)

static func clipped(view_size: Vector2,requested: Rect2) -> Rect2:
	var full := Rect2(Vector2.ZERO,view_size)
	var safe: Rect2 = full.intersection(requested)
	return safe if safe.has_area() else full

static func map_rect(view_size: Vector2,display_safe: Rect2,screen_transform: Transform2D) -> Rect2:
	if not display_safe.has_area() or absf(screen_transform.determinant()) < 0.000001:
		return Rect2(Vector2.ZERO,view_size)
	return clipped(view_size,screen_transform.affine_inverse()*display_safe)

static func for_viewport(viewport: Viewport) -> Rect2:
	# Supported Android/desktop paths use the full viewport; explicit layout
	# overrides still share the clipping/scaling helpers below.
	return Rect2(Vector2.ZERO,viewport.get_visible_rect().size)

static func layout(view_size: Vector2,requested: Rect2) -> Dictionary:
	var safe: Rect2 = clipped(view_size,requested)
	var factor: float = minf(1,minf(safe.size.x/BASE.x,safe.size.y/BASE.y))
	return {"transform":Transform2D(0,Vector2(factor,factor),0,safe.position),"extent":safe.size/factor,"safe":safe}
