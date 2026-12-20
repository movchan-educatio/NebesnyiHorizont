class_name ReflectionProbeStagger
extends RefCounted

## Staggers UPDATE_ONCE ReflectionProbe baking across separate frames (1 probe per
## frame) so iOS Metal never renders 2-4 cubemaps (12-24 full scene passes) in the
## same frame as shader prewarm or first frame entry. Preserves 100% of probes.

const META_TARGET_VIS := "stagger_probe_target_visible"
const META_BAKED := "stagger_probe_baked"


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
