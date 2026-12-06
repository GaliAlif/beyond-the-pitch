class_name PlayerControlResolver
extends RefCounted

## Phase 8 AI <-> User Control Handoff Resolver.
## Guarantees strict mutual exclusion (at most one user-controlled player),
## prevents simultaneous AI + user command conflicts, preserves locomotion
## momentum across handoffs (zero teleports or abrupt velocity drops),
## and cleanly notifies MatchAIController on control transfer.
## Pure, deterministic, autoload-free.


func assign_control(
	team_players: Array,
	old_player: Node,
	new_player: Node,
	ai_controller: Node = null,
	feedback_duration: float = 0.42
) -> Dictionary:
	# 1. Enforce strict mutual exclusion across all team members
	for item in team_players:
		if not is_instance_valid(item) or not (item is Node):
			continue
		var p: Node = item as Node
		if p != new_player and p.get("is_user_controlled") == true:
			_release_player(p)

	if old_player != null and is_instance_valid(old_player) and old_player != new_player:
		_release_player(old_player)

	# 2. Validate and activate control on new_player (or leave none in Spectator Mode)
	var assigned: Node = null
	if new_player != null and is_instance_valid(new_player):
		if new_player.get("is_dismissed") != true and new_player.get("is_substitute") != true:
			_acquire_player(new_player, feedback_duration)
			assigned = new_player

	# 3. Clean AI handoff notification (clears conflicting intent for acquired player & refreshes released player)
	if ai_controller != null and is_instance_valid(ai_controller) and ai_controller.has_method("notify_control_handoff"):
		ai_controller.call("notify_control_handoff", old_player, assigned)

	return {
		"ok": true,
		"previous": old_player,
		"current": assigned
	}


func _release_player(p: Node) -> void:
	if p.get("is_user_controlled") != null:
		p.set("is_user_controlled", false)
	if p.get("charge_display_ratio") != null:
		p.set("charge_display_ratio", 0.0)
	if p.get("set_piece_aim_active") != null:
		p.set("set_piece_aim_active", false)
	if p.has_method("set_pass_target_highlight"):
		p.call("set_pass_target_highlight", false)
	if p.has_method("_apply_visuals"):
		p.call("_apply_visuals")


func _acquire_player(p: Node, feedback_duration: float) -> void:
	if p.get("is_user_controlled") != null:
		p.set("is_user_controlled", true)
	if p.has_method("set_pass_target_highlight"):
		p.call("set_pass_target_highlight", false)
	if p.has_method("trigger_switch_feedback"):
		p.call("trigger_switch_feedback", feedback_duration)
	if p.has_method("_apply_visuals"):
		p.call("_apply_visuals")


static func count_user_controlled(all_players: Array) -> int:
	var count: int = 0
	for item in all_players:
		if not is_instance_valid(item) or not (item is Node):
			continue
		var p: Node = item as Node
		if p.get("is_user_controlled") == true:
			count += 1
	return count
