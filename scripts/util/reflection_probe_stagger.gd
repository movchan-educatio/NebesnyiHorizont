class_name ReflectionProbeStagger
extends RefCounted

## Manages UPDATE_ONCE ReflectionProbe baking cleanly across Desktop and Mobile:
## - Skips baking completely when QualityManager reflections < 2 or Eco Mode is active
##   (sky IBL handles reflections with zero cubemap cost and zero VRAM overhead).
## - On Desktop when reflections >= 2, probes bake one-per-frame behind the loading
##   overlay (via collect_pending_probes / bake_probe_now in SceneLoader) so takeoff
##   has zero mid-flight cubemap-bake freeze.
## - On Mobile HIGH, probes remain staggered post-load so Metal never hits a watchdog stall.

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
		var allow := ReflectionProbeStagger._probes_allowed()
		while idx < probes.size():
			var rp := probes[idx]
			idx += 1
			if rp == null or not is_instance_valid(rp):
				continue
			var want_vis := allow and bool(rp.get_meta(META_TARGET_VIS, true))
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


static func _probes_allowed() -> bool:
	if QualityManager.is_eco_mode():
		return false
	return int(QualityManager.get_value("reflections", 1)) >= 2


static func register_probe(probe: ReflectionProbe, target_visible: bool = true) -> void:
	if probe == null or not is_instance_valid(probe):
		return
	probe.set_meta(META_TARGET_VIS, target_visible)
	probe.set_meta(META_BAKED, false)
	probe.visible = false


static func sync_probe_visibility(probe: ReflectionProbe, target_visible: bool) -> void:
	if probe == null or not is_instance_valid(probe):
		return
	var allow := _probes_allowed()
	var effective := allow and target_visible
	probe.set_meta(META_TARGET_VIS, target_visible)
	if bool(probe.get_meta(META_BAKED, true)):
		probe.visible = effective
	elif not effective:
		probe.visible = false


static func collect_pending_probes(root: Node) -> Array[ReflectionProbe]:
	var result: Array[ReflectionProbe] = []
	if root == null or not is_instance_valid(root):
		return result
	var allow := _probes_allowed()
	for ch in root.find_children("*", "ReflectionProbe", true, false):
		var rp := ch as ReflectionProbe
		if rp == null or not is_instance_valid(rp) or not rp.has_meta(META_TARGET_VIS):
			continue
		if bool(rp.get_meta(META_BAKED, false)):
			continue
		if allow and bool(rp.get_meta(META_TARGET_VIS, true)):
			result.append(rp)
		else:
			rp.set_meta(META_BAKED, true)
			rp.visible = false
	return result


static func activate_staggered(root: Node, tree: SceneTree) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var probes := collect_pending_probes(root)
	if probes.is_empty():
		return 0
	var is_headless := DisplayServer.get_name() == "headless" or tree == null
	var activated := 0
	for rp in probes:
		if not is_instance_valid(root) or not is_instance_valid(rp):
			break
		rp.set_meta(META_BAKED, true)
		rp.visible = true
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
	var probes := collect_pending_probes(root)
	if probes.is_empty():
		return 0

	var is_headless := DisplayServer.get_name() == "headless" or tree == null
	if is_headless:
		for rp in probes:
			if is_instance_valid(rp):
				rp.set_meta(META_BAKED, true)
				rp.visible = true
		return probes.size()

	var mobile_gpu := _is_mobile_gpu()
	var act := _ProbeActivator.new()
	act.name = "_ReflectionProbeActivator"
	act.probes = probes
	act.wait_frames = initial_delay_frames if initial_delay_frames >= 0 else (12 if mobile_gpu else 2)
	act.spacing_frames = spacing_frames if spacing_frames >= 0 else (6 if mobile_gpu else 2)
	root.add_child(act)
	return probes.size()
