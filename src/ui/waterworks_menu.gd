extends HBoxContainer

## 只展示主场景的有效选择和河段报价，规划、扣料和施工均留在世界层。
signal selected(kind: String)

const Assets = preload("res://src/ui/panel_assets.gd")
const Ui = preload("res://src/ui/ui_theme.gd")
const Economy = preload("res://src/economy/economy.gd")
const Network = preload("res://src/world/waterworks_network.gd")
const TITLES := {"wheel": "水车", "wood_bridge": "木桥", "stone_bridge": "石桥"}
var cards := {}
var _title: Label
var _message: Label
var _active := ""
var _lastStatus := {}


func _init() -> void:
	name = "WaterworksMenu"
	hidden.connect(_clearQuote)
	custom_minimum_size.y = 108
	add_theme_constant_override("separation", 8)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for kind: String in TITLES:
		var button := Button.new()
		button.name = kind
		button.accessibility_name = TITLES[kind]
		button.custom_minimum_size.x = 176
		button.focus_mode = Control.FOCUS_NONE
		Ui.apply_button_theme(button)
		button.pressed.connect(selected.emit.bind(kind))
		add_child(button)
		cards[kind] = button
		var body := VBoxContainer.new()
		body.name = "Body"
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_theme_constant_override("separation", 0)
		button.add_child(body)
		var heading := HBoxContainer.new()
		heading.name = "Heading"
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_child(heading)
		var icon := TextureRect.new()
		icon.name = "Artwork"
		icon.texture = Assets.texture("ui.waterworks." + kind)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(50, 46)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_child(icon)
		_label(heading, TITLES[kind], 21, Ui.TEXT_TITLE)
		# 以一格桥、零格渠和四格渠向经济层询价，避免界面另存一份单价。
		if kind == "wheel":
			var base := Economy.waterwork_cost({"kind": kind, "channel": []})
			var unit := Economy.waterwork_cost({"kind": kind, "channel": [0, 1, 2, 3]})
			_label(body, "%d木 %d石 · 配套水渠" % [base.wood, base.stone], 16)
			_label(body, "每4格加%d石 · 向上取整" % (unit.stone - base.stone), 15)
		else:
			var unit := Economy.waterwork_cost({"kind": kind, "cells": [0]})
			var cost := "%d木" % unit.wood
			if unit.has("stone"):
				cost += " %d石" % unit.stone
			_label(body, "每水格 " + cost, 16)
			_label(body, "最宽 %d 格 · 两端干岸" % Network.SPANS[kind], 15)

	var panel := PanelContainer.new()
	panel.name = "Quote"
	panel.add_theme_stylebox_override("panel", Ui.surface("coffee", 12, 6))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(panel)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	panel.add_child(info)
	_title = _label(info, "", 17, Ui.TEXT_TITLE)
	_message = _label(info, "", 16)
	_message.add_theme_constant_override("line_spacing", 0)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.max_lines_visible = 3
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _label(parent: Control, text: String, sizePx: int, color := Ui.TEXT_PRIMARY) -> Label:
	var label := Label.new()
	label.text = text
	Ui.apply_label(label, sizePx, color, HORIZONTAL_ALIGNMENT_CENTER)
	parent.add_child(label)
	return label


## F10 恢复默认布局会复写 Label 文本。再次打开时以主场景重新报价。
func _clearQuote() -> void:
	_lastStatus = {}
	_active = ""


func display(status: Dictionary) -> void:
	if status == _lastStatus or status.kind.is_empty():
		return
	_lastStatus = status
	if status.kind != _active:
		for kind in cards:
			Ui.apply_button_theme(cards[kind], "teal" if kind == status.kind else "wood")
		_active = status.kind
		_title.text = ("自动引渠至广场" if _active == "wheel" else "自动连接两岸") + "  ·  Esc 取消"
	if _message.text != status.message:
		_message.text = status.message
	_message.add_theme_color_override("font_color", Ui.TEXT_SUCCESS if status.ok else Ui.TEXT_ACCENT)
