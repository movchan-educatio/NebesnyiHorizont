extends Label

## Keep flight setup guidance independent of saved preferences and unlocks.
func configure(mode: int, english: bool, map_name: String, detail: String) -> void:
	match mode:
		Global.PlayMode.TUTORIAL:
			text = "Start with takeoff. Follow the on-screen prompts." if english else "Почніть зі зльоту. Далі стежте за підказками на екрані."
		Global.PlayMode.TRAINING:
			text = "Fly freely or pass through the gates in order." if english else "Літайте вільно або проходьте ворота по черзі."
		_:
			text = map_name + " // " + detail
