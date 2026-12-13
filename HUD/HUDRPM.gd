extends Control


var _last_rpm := ["", "", "", ""]


func _ready() -> void:
	visible = false
	for label_name in ["LabelMotor1", "LabelMotor2", "LabelMotor3", "LabelMotor4"]:
		var lbl := get_node_or_null("GridContainer/" + label_name) as Label
		if lbl != null:
			lbl.text = ""


func update_rpm(rpm1: float, rpm2: float, rpm3: float, rpm4: float) -> void:
	var s0 := "%0d" % round(rpm1)
	var s1 := "%0d" % round(rpm2)
	var s2 := "%0d" % round(rpm3)
	var s3 := "%0d" % round(rpm4)
	if s0 != _last_rpm[0]:
		_last_rpm[0] = s0
		$GridContainer/LabelMotor1.text = s0
	if s1 != _last_rpm[1]:
		_last_rpm[1] = s1
		$GridContainer/LabelMotor2.text = s1
	if s2 != _last_rpm[2]:
		_last_rpm[2] = s2
		$GridContainer/LabelMotor3.text = s2
	if s3 != _last_rpm[3]:
		_last_rpm[3] = s3
		$GridContainer/LabelMotor4.text = s3
