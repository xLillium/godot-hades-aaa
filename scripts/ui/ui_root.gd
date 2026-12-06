class_name UiRoot
extends CanvasLayer

## Master STYXBORN UI manager (layer 20, always processing).
## Owns Title, Combat HUD, damage numbers, dialogue/banter, Boon/Pom, Shop, Mirror, Pause,
## Settings and Run Summary. Listens to EventBus requests and pauses the SceneTree while a
## blocking modal is open. Gameplay never needs to reference these nodes directly.

signal modal_opened(modal_id: String)
signal modal_closed(modal_id: String)
signal boon_chosen(boon: Resource, rarity: String)
signal pom_chosen(boon_id: String)
signal shop_item_purchased(item: Dictionary)
signal mirror_upgrade_purchased(upgrade_id: String, new_rank: int)
signal title_play_pressed()

const TitleScreenScript := preload("res://scripts/ui/title_screen.gd")
const CombatHudScript := preload("res://scripts/ui/combat_hud.gd")
const DamageNumbersScript := preload("res://scripts/ui/damage_numbers.gd")
const DialogueOverlayScript := preload("res://scripts/ui/dialogue_overlay.gd")
const BoonModalScript := preload("res://scripts/ui/boon_modal.gd")
const ShopModalScript := preload("res://scripts/ui/shop_modal.gd")
const MirrorModalScript := preload("res://scripts/ui/mirror_modal.gd")
const PauseModalScript := preload("res://scripts/ui/pause_modal.gd")
const SettingsModalScript := preload("res://scripts/ui/settings_modal.gd")
const RunSummaryModalScript := preload("res://scripts/ui/run_summary_modal.gd")

@export var auto_listen_event_bus: bool = true
@export var summary_delay_sec: float = 1.1

@onready var title_screen: TitleScreenScript = $TitleScreen as TitleScreenScript
@onready var combat_hud: CombatHudScript = $CombatHud as CombatHudScript
@onready var damage_numbers: DamageNumbersScript = $DamageNumbersLayer as DamageNumbersScript
@onready var dialogue_overlay: DialogueOverlayScript = $DialogueOverlay as DialogueOverlayScript
@onready var boon_modal: BoonModalScript = $BoonModal as BoonModalScript
@onready var shop_modal: ShopModalScript = $ShopModal as ShopModalScript
@onready var mirror_modal: MirrorModalScript = $MirrorModal as MirrorModalScript
@onready var run_summary_modal: RunSummaryModalScript = $RunSummaryModal as RunSummaryModalScript
@onready var pause_modal: PauseModalScript = $PauseModal as PauseModalScript
@onready var settings_modal: SettingsModalScript = $SettingsModal as SettingsModalScript

var gameplay_active: bool = false
var _blocking: Dictionary = {}
var _tree_paused_by_ui: bool = false
var _settings_return: String = ""
var _pending_offer_god: String = ""
var _pending_offer_choices: Array = []
var _offer_after_dialogue: bool = false
## True while a full illustrated conversation is up: the live combat HUD is fully hidden (as in
## Hades) so no Boon slots, HP bar or currency numbers bleed through behind the dialogue.
var _dialogue_hud_hidden: bool = false
## Live in-world Kaelen hidden while his own illustrated portrait speaks (or during Hub talks), so
## a tiny duplicate sprite never peeks out above the KAELEN nameplate. Restored on finish/close.
var _hidden_dialogue_player: CanvasItem = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	SettingsModalScript.apply_saved_settings()
	_wire_modal(boon_modal, "boon")
	_wire_modal(shop_modal, "shop")
	_wire_modal(mirror_modal, "mirror")
	_wire_modal(run_summary_modal, "run_summary")
	_wire_modal(pause_modal, "pause")
	_wire_modal(settings_modal, "settings")
	boon_modal.boon_chosen.connect(func(b: Resource, r: String) -> void: boon_chosen.emit(b, r))
	boon_modal.pom_chosen.connect(func(bid: String) -> void: pom_chosen.emit(bid))
	shop_modal.item_purchased.connect(func(it: Dictionary) -> void: shop_item_purchased.emit(it))
	mirror_modal.upgrade_purchased.connect(func(uid: String, rank: int) -> void: mirror_upgrade_purchased.emit(uid, rank))
	pause_modal.settings_requested.connect(_open_settings_from.bind("pause"))
	pause_modal.hub_requested.connect(_on_pause_hub)
	title_screen.settings_requested.connect(_open_settings_from.bind("title"))
	title_screen.play_requested.connect(func() -> void: title_play_pressed.emit())
	dialogue_overlay.conversation_started.connect(_on_dialogue_started)
	dialogue_overlay.conversation_finished.connect(_on_dialogue_finished)
	if auto_listen_event_bus:
		EventBus.boon_modal_requested.connect(show_boon_modal)
		EventBus.pom_modal_requested.connect(show_pom_modal)
		EventBus.shop_modal_requested.connect(show_shop_modal)
		EventBus.mirror_modal_requested.connect(show_mirror_modal)
		EventBus.dialogue_requested.connect(_on_dialogue_requested)
		EventBus.run_started.connect(_on_run_started)
		EventBus.run_ended.connect(_on_run_ended)
	combat_hud.visible = false
	damage_numbers.visible = false
	title_screen.visible = false


# === Public API ==========================================================================
func show_title() -> void:
	close_all_modals()
	gameplay_active = false
	combat_hud.visible = false
	damage_numbers.visible = false
	damage_numbers.clear_all()
	title_screen.open_title()
	EventBus.music_state_requested.emit("title")


func enter_gameplay_hud() -> void:
	title_screen.visible = false
	gameplay_active = true
	combat_hud.visible = not _dialogue_hud_hidden
	damage_numbers.visible = true
	combat_hud.sync_from_run()


func hide_hud() -> void:
	gameplay_active = false
	combat_hud.visible = false
	damage_numbers.visible = false


func show_boon_modal(god_id: String, choices: Array) -> void:
	_close_competing("boon")
	boon_modal.open_offer(god_id, choices)


## Plays the god's boon greeting (DialogueBank "boon_offer") and then opens the Boon modal.
func present_boon_offer(god_id: String, choices: Array, with_banter: bool = true) -> void:
	if with_banter and _play_offer_banter(god_id):
		_pending_offer_god = god_id
		_pending_offer_choices = choices.duplicate()
		_offer_after_dialogue = true
	else:
		show_boon_modal(god_id, choices)


func show_pom_modal(upgradable_boons: Array) -> void:
	_close_competing("boon")
	boon_modal.open_pom(upgradable_boons)


func show_shop_modal(items: Array) -> void:
	_close_competing("shop")
	shop_modal.open_shop(items)


func show_mirror_modal() -> void:
	_close_competing("mirror")
	mirror_modal.open_mirror()


func show_pause_modal() -> void:
	if pause_modal.is_open:
		return
	pause_modal.open_pause()


func show_settings_modal() -> void:
	_open_settings_from(_settings_return)


## Full illustrated conversation. `lines`: Array of String or {"speaker_id", "text"}.
func show_dialogue(speaker_id: String, speaker_name: String = "", subtitle: String = "", portrait_id: String = "", accent_color: Color = Color(0.0, 0.0, 0.0, 0.0), lines: Array = [], pause_game: bool = true) -> void:
	var use_lines: Array = lines
	if use_lines.is_empty():
		use_lines = DialogueBank.pick_lines(speaker_id, "boon_offer")
	dialogue_overlay.show_dialogue(speaker_id, speaker_name, subtitle, portrait_id, accent_color, use_lines, pause_game)


## Picks a DialogueBank variant for `context` and plays it. Returns false when none exists.
func show_banter(speaker_id: String, context: String, pause_game: bool = true) -> bool:
	var lines: Array[String] = DialogueBank.pick_lines(speaker_id, context)
	if lines.is_empty():
		return false
	var sp: Dictionary = DialogueBank.get_speaker(speaker_id)
	dialogue_overlay.show_dialogue(speaker_id, String(sp.get("name", "")), String(sp.get("subtitle", "")), String(sp.get("portrait_id", speaker_id)), sp.get("accent", UnderworldTheme.GOLD) as Color, lines, pause_game)
	return true


## Compact non-blocking banter strip (never pauses). `at_left` docks it bottom-left (used in shops).
func show_bark(speaker_id: String, text: String = "", context: String = "", at_left: bool = false) -> void:
	dialogue_overlay.show_bark(speaker_id, text, context, at_left)


func show_run_summary(victory: bool, summary: Dictionary) -> void:
	_close_competing("run_summary")
	if dialogue_overlay.is_active:
		dialogue_overlay.skip_all()
	run_summary_modal.open_summary(victory, summary)


func show_banner(title: String, subtitle: String = "", color: Color = UnderworldTheme.GOLD, duration: float = 2.4) -> void:
	combat_hud.show_banner(title, subtitle, color, duration)


func spawn_damage_number(world_pos: Vector2, amount: int, kind: String = "normal", tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	damage_numbers.spawn_world(world_pos, amount, kind, tint)


func close_all_modals() -> void:
	for m: UnderworldModal in [boon_modal, shop_modal, mirror_modal, run_summary_modal, pause_modal, settings_modal]:
		if m.is_open:
			m.close_immediate()
	if dialogue_overlay.is_active:
		_offer_after_dialogue = false
		dialogue_overlay.skip_all()
	_blocking.clear()
	_restore_dialogue_player()
	_update_pause()


func is_modal_open() -> bool:
	return not _blocking.is_empty()


func is_blocking(modal_id: String) -> bool:
	return _blocking.has(modal_id)


# === Internals ============================================================================
func _wire_modal(m: UnderworldModal, modal_id: String) -> void:
	m.opened.connect(_on_modal_opened.bind(modal_id))
	m.closed.connect(_on_modal_closed.bind(modal_id))


func _close_competing(keep_id: String) -> void:
	for m: UnderworldModal in [boon_modal, shop_modal, mirror_modal, pause_modal, settings_modal]:
		if m.is_open and _id_of(m) != keep_id:
			m.close_immediate()


func _id_of(m: UnderworldModal) -> String:
	if m == boon_modal:
		return "boon"
	if m == shop_modal:
		return "shop"
	if m == mirror_modal:
		return "mirror"
	if m == pause_modal:
		return "pause"
	if m == settings_modal:
		return "settings"
	return "run_summary"


func _on_modal_opened(modal_id: String) -> void:
	damage_numbers.clear_all()
	_blocking[modal_id] = true
	_update_pause()
	modal_opened.emit(modal_id)


func _on_modal_closed(modal_id: String) -> void:
	_blocking.erase(modal_id)
	_update_pause()
	modal_closed.emit(modal_id)
	if modal_id == "settings":
		if _settings_return == "pause" and pause_modal.is_open:
			pause_modal._focus_default()
		elif _settings_return == "title" and title_screen.visible:
			title_screen.focus_default()
		_settings_return = ""


func _update_pause() -> void:
	if not is_inside_tree():
		return
	var want: bool = not _blocking.is_empty()
	combat_hud.set_dimmed(want or _dialogue_hud_hidden)
	damage_numbers.visible = gameplay_active and not want and not _dialogue_hud_hidden
	if want and not _blocking.has("shop"):
		dialogue_overlay.clear_bark()
	if want == _tree_paused_by_ui:
		return
	_tree_paused_by_ui = want
	get_tree().paused = want
	EventBus.game_paused_changed.emit(want)


func _open_settings_from(origin: String) -> void:
	_settings_return = origin
	settings_modal.open_settings()


func _on_pause_hub() -> void:
	close_all_modals()
	EventBus.return_to_hub_requested.emit()


func _hide_dialogue_player() -> void:
	if _hidden_dialogue_player != null and is_instance_valid(_hidden_dialogue_player):
		return
	_hidden_dialogue_player = null
	var hero: CanvasItem = get_tree().get_first_node_in_group("player") as CanvasItem
	if hero != null and hero.visible:
		hero.visible = false
		_hidden_dialogue_player = hero


func _restore_dialogue_player() -> void:
	if _hidden_dialogue_player != null and is_instance_valid(_hidden_dialogue_player):
		_hidden_dialogue_player.visible = true
	_hidden_dialogue_player = null


func _on_dialogue_started(speaker_id: String, blocking: bool) -> void:
	# Hide the top chamber banner at once so it never floats behind the speaker's dialogue box.
	combat_hud.set_banner_suppressed(true)
	# Hide the whole live combat HUD on frame 1 (snap, no fade) — the tree may already be paused.
	_dialogue_hud_hidden = true
	combat_hud.set_dimmed(true, true)
	combat_hud.visible = false
	damage_numbers.clear_all()
	damage_numbers.visible = false
	if speaker_id.to_lower() == "kaelen" or dialogue_overlay.involves_speaker("kaelen") or not RunManager.in_run:
		_hide_dialogue_player()
	if blocking:
		_blocking["dialogue"] = true
		_update_pause()


func _on_dialogue_finished(_speaker_id: String) -> void:
	_dialogue_hud_hidden = false
	_restore_dialogue_player()
	# Restore the HUD cleanly (fades back in from 0 via _update_pause -> set_dimmed(false)).
	combat_hud.visible = gameplay_active
	combat_hud.set_banner_suppressed(false)
	_blocking.erase("dialogue")
	_update_pause()
	if _offer_after_dialogue:
		_offer_after_dialogue = false
		var god: String = _pending_offer_god
		var choices: Array = _pending_offer_choices
		_pending_offer_choices = []
		show_boon_modal(god, choices)


func _on_dialogue_requested(speaker_id: String, speaker_name: String, subtitle: String, portrait_id: String, accent_color: Color, lines: Array) -> void:
	dialogue_overlay.show_dialogue(speaker_id, speaker_name, subtitle, portrait_id, accent_color, lines, true)


func _play_offer_banter(god_id: String) -> bool:
	var ctx: String = "boon_offer_repeat" if RunManager.has_god_boon(god_id) else "boon_offer"
	if god_id == "duo":
		return false
	return show_banter(god_id, ctx, true)


func _on_run_started() -> void:
	enter_gameplay_hud()


func _on_run_ended(victory: bool, summary: Dictionary) -> void:
	var t: SceneTreeTimer = get_tree().create_timer(summary_delay_sec, true, false, true)
	await t.timeout
	if not is_inside_tree():
		return
	show_run_summary(victory, summary)


func _unhandled_input(event: InputEvent) -> void:
	if not gameplay_active or title_screen.visible:
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		if _blocking.is_empty() and not dialogue_overlay.is_active:
			get_viewport().set_input_as_handled()
			show_pause_modal()
