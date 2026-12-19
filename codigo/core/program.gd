class_name Program
extends RefCounted
## A robot's program: what it does once when it turns on, what it does again and again, and its
## variables. It goes to and from JSON; odd data never breaks it, it just keeps what it can read.

signal changed

const VERSION := 1
const VAR_MAX := 12

var on_start: Array[CodeBlock] = []
var forever: Array[CodeBlock] = []
var variables := PackedStringArray()


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"on_start": on_start.map(func(b: CodeBlock) -> Dictionary: return b.to_dict()),
		"forever": forever.map(func(b: CodeBlock) -> Dictionary: return b.to_dict()),
		"variables": Array(variables),
	}


## Never null: an empty program, or whatever could be read.
static func from_dict(d: Variant) -> Program:
	var p := Program.new()
	if not (d is Dictionary):
		return p
	p.on_start = CodeBlock.list_from(d.get("on_start"))
	p.forever = CodeBlock.list_from(d.get("forever"))
	var vars: Variant = d.get("variables")
	if vars is Array:
		for v in vars:
			if v is String:
				var name: String = v.strip_edges()
				if name.length() >= 1 and name.length() <= VAR_MAX and not p.variables.has(name):
					p.variables.append(name)
	return p


## Puts orders into `list` (on_start, forever, or the body / else_body of one of this program's
## blocks) at `index`. False, with nothing changed, if one of them is not an order, is already in the
## program, or the list is not this program's.
func insert(list: Array, index: int, blocks: Array) -> bool:
	if blocks.is_empty() or not _owns_list(list):
		return false
	for b in blocks:
		if not (b is CodeBlock) or not BlockDefs.fits(b.type, &"list") or _holds(b):
			return false
	index = clampi(index, 0, list.size())
	for i in blocks.size():
		list.insert(index + i, blocks[i])
	changed.emit()
	return true


## Takes a block out. An order comes out with every order below it in its list (and all they hold); a
## value comes out alone and leaves its hole empty. Empty if the block is not in the program.
func detach(block: CodeBlock) -> Array[CodeBlock]:
	var out: Array[CodeBlock] = []
	var found := _find(block)
	if found.is_empty():
		return out
	if found.has("list"):
		var list: Array = found.list
		var i: int = found.index
		for b in list.slice(i):
			out.append(b)
		list.resize(i)
	else:
		found.parent.args[found.index] = null
		out.append(block)
	changed.emit()
	return out


## Takes out only this block: an order leaves its list with what it holds (body, else_body, values) and
## the orders below it move up; a value leaves its hole empty. False, with nothing changed, if the block
## is not in the program.
func remove_one(block: CodeBlock) -> bool:
	var found := _find(block)
	if found.is_empty():
		return false
	if found.has("list"):
		(found.list as Array).remove_at(found.index)
	else:
		found.parent.args[found.index] = null
	changed.emit()
	return true


## Fills hole `index` of `parent`: a float goes into its range, a block must fit the hole (and not be
## in the program already), null empties it. `parent` may still be outside the program (a block being
## put together); `changed` only goes out when it is in it.
func put_value(parent: CodeBlock, index: int, value: Variant) -> bool:
	if parent == null:
		return false
	var spec := BlockDefs.arg_spec(parent.type, index)
	if spec.is_empty():
		return false
	var v: Variant = value
	if value is float or value is int:
		if spec.kind == &"bool":
			return false
		v = BlockDefs.clamp_arg(parent.type, index, float(value))
	elif value is CodeBlock:
		if not BlockDefs.fits(value.type, spec.kind) or _holds(value) or inside(parent, value):
			return false
	elif value != null:
		return false
	if typeof(parent.args[index]) == typeof(v) and parent.args[index] == v:
		return true
	parent.args[index] = v
	if _holds(parent):
		changed.emit()
	return true


## A new variable: spaces trimmed, 1 to 12 characters, no repeats.
func add_variable(name: String) -> bool:
	name = name.strip_edges()
	if name.length() < 1 or name.length() > VAR_MAX or variables.has(name):
		return false
	variables.append(name)
	changed.emit()
	return true


## Removes a variable; its blocks keep their place but name nothing (and do nothing).
func remove_variable(name: String) -> void:
	var i := variables.find(name)
	if i < 0:
		return
	variables.remove_at(i)
	for b in _all_blocks():
		if b.var_name == name:
			b.var_name = ""
	changed.emit()


## Picks the variable of a variable block (one of the program's variables, or "" for none).
func set_var(block: CodeBlock, name: String) -> bool:
	if block == null or not BlockDefs.def(block.type).get("text", "").contains("{var}"):
		return false
	if name != "" and not variables.has(name):
		return false
	if block.var_name == name:
		return true
	block.var_name = name
	if _holds(block):
		changed.emit()
	return true


## Becomes a copy of `other` (loading from the library): new blocks, never shared ones. The lists
## stay the same objects (only their blocks change), so whoever shows them keeps showing this program.
func assign(other: Program) -> void:
	var copy := Program.from_dict(other.to_dict())
	on_start.assign(copy.on_start)
	forever.assign(copy.forever)
	variables = copy.variables
	changed.emit()


## True if `block` is `root` or anywhere inside it.
static func inside(block: CodeBlock, root: CodeBlock) -> bool:
	var stack: Array = [root]
	var seen := {}
	while not stack.is_empty():
		var b: CodeBlock = stack.pop_back()
		if b == block:
			return true
		if seen.has(b):
			continue
		seen[b] = true
		stack.append_array(b.body)
		stack.append_array(b.else_body)
		for a in b.args:
			if a is CodeBlock:
				stack.append(a)
	return false


## Where a block sits in this program: {list, index} for an order, {parent, index} for a value; {}
## if it is not in it.
func place_of(block: CodeBlock) -> Dictionary:
	return _find(block)


## Every block of the program, values included.
func _all_blocks() -> Array[CodeBlock]:
	var out: Array[CodeBlock] = []
	var stack: Array = [on_start, forever]
	while not stack.is_empty():
		var list: Array = stack.pop_back()
		for b in list:
			out.append(b)
			stack.append(b.body)
			stack.append(b.else_body)
			stack.append(b.args.filter(func(a: Variant) -> bool: return a is CodeBlock))
	return out


func _holds(block: CodeBlock) -> bool:
	return _all_blocks().has(block)


func _owns_list(list: Array) -> bool:
	if is_same(list, on_start) or is_same(list, forever):
		return true
	for b in _all_blocks():
		if is_same(list, b.body) or is_same(list, b.else_body):
			return true
	return false


## Where a block sits: {list, index} for an order, {parent, index} for a value; {} if nowhere.
func _find(block: CodeBlock) -> Dictionary:
	for list in [on_start, forever]:
		var i: int = list.find(block)
		if i >= 0:
			return {"list": list, "index": i}
	for b in _all_blocks():
		for list in [b.body, b.else_body]:
			var i: int = list.find(block)
			if i >= 0:
				return {"list": list, "index": i}
		for i in b.args.size():
			if is_same(b.args[i], block):
				return {"parent": b, "index": i}
	return {}
