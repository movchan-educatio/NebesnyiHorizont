class_name ReflectionProbeStagger
extends RefCounted

## Staggers UPDATE_ONCE ReflectionProbe baking across separate frames AFTER the
## loading screen closes so iOS Metal never renders 2-4 cubemaps (12-24 full scene
## passes) while the player is waiting on the loading overlay. Preserves 100% of probes.

const META_TARGET_VIS := "stagger_probe_target_visible"
const META_BAKED := "stagger_probe_baked"


class _ProbeActivator:
	extends Node
	var probes: Array[ReflectionProbe] = []
	var wait_frames: int = 0
	var spacing_frames: int = 6
	var idx: int = 0

	func _process(_delta: float) -> void:
		if wait_frames > 0:
			wait_frames -= 1
			return
		while idx < probes.size():
			var rp := probes[idx]
			idx += 1
			if rp == null or not is_instance_valid(rp):
				continue
			var want_vis := bool(rp.get_meta(META_TARGET_VIS, true))
			rp.set_meta(META_BAKED, true)
			rp.visible = want_vis
			if want_vis:
				wait_frames = spacing_frames
				if idx < probes.size():
					return
		queue_free()


static func _is_mobile_gpu() -> bool:
	return DisplayServer.get_name() != "headless" \
			and ((OS.get_name() in ["iOS", "Android"]) or OS.has_feature("mobile"))


static func register_probe(probe: ReflectionProbe, target_visible: bool = true) -> void:
	if probe == null or not is_instance_valid(probe):
		return
	probe.set_meta(META_TARGET_VIS, target_visible)
	probe.set_meta(META_BAKED, false)
	probe.visible = false


static func sync_probe_visibility(probe: ReflectionProbe, target_visible: bool) -> void:
	if probe == null or not is_instance_valid(probe):
		return
	probe.set_meta(META_TARGET_VIS, target_visible)
	if bool(probe.get_meta(META_BAKED, true)):
		probe.visible = target_visible


static func activate_staggered(root: Node, tree: SceneTree) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var probes: Array[ReflectionProbe] = []
	for ch in root.find_children("*", "ReflectionProbe", true, false):
		var rp := ch as ReflectionProbe
		if rp != null and is_instance_valid(rp) and rp.has_meta(META_TARGET_VIS):
			probes.append(rp)
	if probes.is_empty():
		return 0

	var is_headless := DisplayServer.get_name() == "headless" or tree == null
	var activated := 0
	for rp in probes:
		if not is_instance_valid(root) or not is_instance_valid(rp):
			break
		var want_vis := bool(rp.get_meta(META_TARGET_VIS, true))
		rp.set_meta(META_BAKED, true)
		rp.visible = want_vis
		if want_vis:
			activated += 1
			if not is_headless:
				await tree.process_frame
	return activated


static func activate_deferred_post_load(root: Node, tree: SceneTree,
		initial_delay_frames: int = -1, spacing_frames: int = -1) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var existing := root.get_node_or_null("_ReflectionProbeActivator")
	if existing != null and is_instance_valid(existing):
		return 0
	var probes: Array[ReflectionProbe] = []
	for ch in root.find_children("*", "ReflectionProbe", true, false):
		var rp := ch as ReflectionProbe
		if rp != null and is_instance_valid(rp) and rp.has_meta(META_TARGET_VIS) \
				and not bool(rp.get_meta(META_BAKED, false)):
			probes.append(rp)
	if probes.is_empty():
		return 0

	var is_headless := DisplayServer.get_name() == "headless" or tree == null
	if is_headless:
		var activated := 0
		for rp in probes:
			if not is_instance_valid(rp):
				continue
			var want_vis := bool(rp.get_meta(META_TARGET_VIS, true))
			rp.set_meta(META_BAKED, true)
			rp.visible = want_vis
			if want_vis:
				activated += 1
		return activated

	var mobile_gpu := _is_mobile_gpu()
	var act := _ProbeActivator.new()
	act.name = "_ReflectionProbeActivator"
	act.probes = probes
	act.wait_frames = initial_delay_frames if initial_delay_frames >= 0 else (12 if mobile_gpu else 4)
	act.spacing_frames = spacing_frames if spacing_frames >= 0 else (6 if mobile_gpu else 2)
	root.add_child(act)
	return probes.size()
