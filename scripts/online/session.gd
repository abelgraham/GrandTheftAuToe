extends Node
## WebSocket session for online free roam. Owns the connection and the roam view;
## the lobby/HUD only talk to it through the signals and methods below.
## Credentials are sent once in the join message and never stored or logged.

signal status_changed(message: String)
signal joined(my_id: int)
signal snapshot(data: Dictionary)
signal chat_received(id: int, sender: String, text: String, nearby: bool)
signal disconnected(reason: String)
signal admin_info(data: Dictionary)
signal health_changed(hp: int, max_hp: int, invuln: bool)  # server-authoritative, display only
signal look_result(ok: bool, look: Dictionary)  # answer to set_look(); look = what the server kept
signal combat_event(kind: String, data: Dictionary)        # "hit", "down", "respawn" (all players)

static func account_endpoint(url: String) -> bool:
	# The SSH tunnel terminates at a TLS server with our bundled public certificate.
	if OS.has_feature("web"):
		return url == "wss://ergot.xyz/game"
	return url in ["wss://ergot.xyz:9443/", "wss://127.0.0.1:9443/"]
const CHAT_MAX := 160
const MAX_PACKET := 65536
const CONNECT_TIMEOUT := 12.0
const WELCOME_TIMEOUT := 12.0
const SILENCE_TIMEOUT := 15.0
const INPUT_INTERVAL := 1.0 / 30.0
const CHAT_INTERVAL := 0.6
const LOOK_INTERVAL := 2.2  # the server accepts one look change per 2 s

enum Phase { IDLE, CONNECTING, WELCOME, ACTIVE }

var roam
var _peer: WebSocketPeer
var _phase := Phase.IDLE
var _join_payload := ""
var _timer := 0.0
var _silence := 0.0
var rtt := 0.0          # smoothed round trip in seconds (0 until the first pong)
var _ping_clock := 0.0
var _input_clock := 0.0
var _last_chat := -10.0
var _my_id := 0
var is_admin := false  # only a hint for the UI; the server enforces every admin action
var _controls := true
var server_look := {}   # last look the server confirmed for me ({} = none / old server)
var my_look := {}       # what I show: my local pick, else the server's
var _last_look := -10.0
var _look_due := false  # a local pick still has to reach the server


var _prebuilt: Node3D = null   # the town, built before we open the socket
var _attempt := 0


func connect_to(endpoint: String, guest_name: String, credential: String) -> void:
	_teardown(true)
	var url := endpoint.strip_edges()
	var use_token := not credential.is_empty()
	var err := _validate(url, use_token)
	if not err.is_empty():
		disconnected.emit(err)
		return
	var payload := {"type": "join"}
	if use_token:
		payload["token"] = credential
	else:
		payload["guest"] = guest_name
	_join_payload = JSON.stringify(payload)
	payload.clear()
	# Build the town first. Doing it after joining froze the game for seconds without reading the socket, and the
	# server hung up on desktop players as a "slow connection" (browsers buffer for us, native does not).
	_attempt += 1
	var mine := _attempt
	status_changed.emit("Loading St. Cloud")
	await get_tree().process_frame
	await get_tree().process_frame
	if mine != _attempt or not is_inside_tree():
		return   # cancelled while loading
	_prebuild_world()
	await get_tree().process_frame
	if mine != _attempt:
		return
	_peer = WebSocketPeer.new()
	_peer.inbound_buffer_size = MAX_PACKET * 64  # holds the backlog that arrives while the town builds (30 Hz)
	_peer.max_queued_packets = 4096
	var tls: TLSOptions = null
	if not OS.has_feature("web") and account_endpoint(url):
		var trust := X509Certificate.new()
		if trust.load_from_string(FileAccess.get_file_as_string("res://assets/ergot.crt")) != OK:
			_fail("Ergot server certificate unavailable.")
			return
		tls = TLSOptions.client(trust, "ergot.xyz")
	if _peer.connect_to_url(url, tls) != OK:
		_teardown(false)
		disconnected.emit("Could not start the connection.")
		return
	_phase = Phase.CONNECTING
	_timer = 0.0
	status_changed.emit("Connecting")
	set_process(true)


func _prebuild_world() -> void:
	if _prebuilt != null:
		return
	_prebuilt = WorldBuilder.new()
	_prebuilt.name = "World"
	add_child(_prebuilt)
	var was := WorldBuilder.story_interiors
	WorldBuilder.story_interiors = true   # current servers have walk-in buildings
	(_prebuilt as WorldBuilder).build(false)
	WorldBuilder.story_interiors = was


func _validate(url: String, use_token: bool) -> String:
	if use_token:
		if not account_endpoint(url):
			return "Use the trusted Ergot server or native SSH tunnel."
		return ""
	var local := RegEx.create_from_string("^ws://127[.]0[.]0[.]1:[0-9]{1,5}/$")
	var secure := RegEx.create_from_string("^wss://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[A-Za-z0-9/_.-]*$")
	if local.search(url) or secure.search(url):
		return ""
	return "Guests may use a wss:// server or ws://127.0.0.1:port/ only."


func leave() -> void:
	_teardown(true)


func set_controls_enabled(value: bool) -> void:
	_controls = value
	if roam:
		roam.set_controls_enabled(value)


## Choose my avatar look (validated locally; sent as ints only). Before joining it is only remembered,
## and goes out once the welcome arrives. Returns false when the look is unusable or too frequent.
func set_look(raw: Dictionary) -> bool:
	var look := AvatarLook.clean(raw)
	if look.is_empty():
		return false
	AvatarLook.save_local(look)
	my_look = look
	if roam:
		roam.set_own_look(look)
	_look_due = true
	return _flush_look()


func _flush_look() -> bool:
	if not _look_due or _phase != Phase.ACTIVE:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_look < LOOK_INTERVAL:
		return false
	_last_look = now
	_look_due = false
	var out := {}
	for k in my_look:
		out[k] = int(my_look[k])
	_send({"type": "look", "look": out})
	return true


func send_chat(text: String, nearby: bool) -> void:
	if _phase != Phase.ACTIVE:
		return
	var clean := _clean(text, CHAT_MAX)
	var now := Time.get_ticks_msec() / 1000.0
	if clean.is_empty() or now - _last_chat < CHAT_INTERVAL:
		return
	_last_chat = now
	_send({"type": "chat", "text": clean, "nearby": nearby})


func _clean(text: String, limit: int) -> String:
	var out := ""
	for ch in text:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.strip_edges().substr(0, limit)


func _send(data: Dictionary) -> void:
	if _peer and _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peer.send_text(JSON.stringify(data))


func _process(delta: float) -> void:
	if _peer == null:
		set_process(false)
		return
	_peer.poll()
	var state := _peer.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED and _peer.get_available_packet_count() == 0:
		var why := "Connection closed."
		if _phase == Phase.CONNECTING:
			why = "Could not reach the server."
		_fail(why)
		return
	_timer += delta
	match _phase:
		Phase.CONNECTING:
			if state == WebSocketPeer.STATE_OPEN:
				_peer.send_text(_join_payload)
				_join_payload = ""
				_phase = Phase.WELCOME
				_timer = 0.0
				status_changed.emit("Waiting for the server")
			elif _timer > CONNECT_TIMEOUT:
				_fail("Connection timed out.")
				return
		Phase.WELCOME:
			if _timer > WELCOME_TIMEOUT:
				_fail("The server did not respond.")
				return
		Phase.ACTIVE:
			_silence += delta
			if _silence > SILENCE_TIMEOUT:
				_fail("Lost contact with the server.")
				return
			_send_input(delta)
			_ping_clock += delta
			if _ping_clock >= 2.0:
				_ping_clock = 0.0
				_send({"type": "ping", "t": Time.get_ticks_msec()})
			if _look_due:
				_flush_look()
	while _peer and _peer.get_available_packet_count() > 0:
		var pkt := _peer.get_packet()
		if pkt.size() > MAX_PACKET:
			continue
		_handle(pkt.get_string_from_utf8())


func _send_input(delta: float) -> void:
	_input_clock += delta
	if _input_clock < INPUT_INTERVAL or roam == null:
		return
	_input_clock = minf(_input_clock - INPUT_INTERVAL, INPUT_INTERVAL)
	var inp: Dictionary = roam.read_input()
	_send({"type": "input", "x": float(inp.get("x", 0.0)), "z": float(inp.get("z", 0.0)),
		"run": bool(inp.get("run", false)), "jump": bool(inp.get("jump", false))})


func _handle(text: String) -> void:
	var msg = JSON.parse_string(text)
	if not (msg is Dictionary):
		return
	_silence = 0.0
	match str(msg.get("type", "")):
		"welcome":
			if _phase == Phase.WELCOME:
				_on_welcome(msg)
		"state":
			if _phase == Phase.ACTIVE:
				if roam:
					roam.apply_snapshot(msg)
				snapshot.emit(msg)
		"chat":
			if _phase == Phase.ACTIVE:
				if roam and roam.fx:
					roam.fx.emote(int(msg.get("id", 0)), "Idle_Talking_Loop", 2.5)
				chat_received.emit(int(msg.get("id", 0)), _clean(str(msg.get("sender", "?")), 24),
					_clean(str(msg.get("text", "")), CHAT_MAX), bool(msg.get("nearby", false)))
		"look_ack":
			if _phase == Phase.ACTIVE:
				_on_look_ack(msg)
		"health":
			if _phase == Phase.ACTIVE:
				var mx := clampi(int(msg.get("max_hp", 100)), 1, 1000)
				health_changed.emit(clampi(int(msg.get("hp", mx)), 0, mx), mx, bool(msg.get("invuln", false)))
		"pong":
			if _phase == Phase.ACTIVE and msg.get("t") is float:
				var sample := (Time.get_ticks_msec() - int(msg.t)) / 1000.0
				if sample >= 0.0 and sample < 5.0:
					rtt = sample if rtt <= 0.0 else lerpf(rtt, sample, 0.3)
					if roam:
						roam.rtt = rtt
		"shot":
			if _phase == Phase.ACTIVE and roam and roam.district:
				roam.district.shot(msg)
		"crash":
			if _phase == Phase.ACTIVE and roam:
				roam.crash(msg)
		"tumble":
			if _phase == Phase.ACTIVE and roam:
				roam.tumble(msg)
		"bump", "shove", "emote", "officer_shot", "carjack":
			if _phase == Phase.ACTIVE and roam and roam.fx:
				roam.fx.world_event(str(msg.get("type")), msg)
		"hit", "down", "respawn", "arrest":
			if _phase == Phase.ACTIVE and roam and roam.district and msg.get("src") == "punch":
				roam.district.punch(int(msg.get("by", 0)))
			if _phase == Phase.ACTIVE and roam and roam.district:
				roam.district.note_combat(str(msg.get("type")), msg)
			if _phase == Phase.ACTIVE and roam and msg.get("type") == "hit":
				roam.note_hit(msg)
			if _phase == Phase.ACTIVE and roam and roam.fx:
				roam.fx.combat(str(msg.get("type")), msg)
			if _phase == Phase.ACTIVE:
				combat_event.emit(str(msg.get("type")), msg)
		"admin_info":
			if _phase == Phase.ACTIVE and is_admin:
				admin_info.emit(msg)
		"error":
			_fail(_clean(str(msg.get("message", "Server error.")), 200))


func _on_welcome(msg: Dictionary) -> void:
	_my_id = int(msg.get("id", 0))
	if _my_id <= 0:
		_fail("The server sent an invalid welcome.")
		return
	is_admin = msg.get("admin", false) == true
	status_changed.emit("Loading St. Cloud")
	roam = load("res://scripts/online/roam.gd").new()
	add_child(roam)
	roam.walk_ins = msg.get("interiors", false) == true   # absent on older servers: solid buildings
	if _prebuilt != null:
		if roam.walk_ins:
			remove_child(_prebuilt)
			roam.add_child(_prebuilt)
			roam.world = _prebuilt
		else:
			_prebuilt.queue_free()   # old server: setup builds the solid version
		_prebuilt = null
	server_look = AvatarLook.clean(msg.get("look", {}))
	var saved := AvatarLook.load_saved()
	my_look = saved if not saved.is_empty() else server_look
	roam.server_crashes = msg.get("crashes", false) == true
	roam.load_wrecks(msg.get("wrecks", {}))
	if not my_look.is_empty():
		roam.set_own_look(my_look)
	_look_due = not saved.is_empty() and saved != server_look
	roam.setup(_my_id)
	roam.set_controls_enabled(_controls)
	roam.interact_requested.connect(_on_interact)
	roam.action_requested.connect(_send)
	roam.attack_requested.connect(func() -> void: _send({"type": "punch"}))
	var mx := clampi(int(msg.get("max_hp", 100)), 1, 1000)
	health_changed.emit(clampi(int(msg.get("hp", mx)), 0, mx), mx, false)
	_phase = Phase.ACTIVE
	_silence = 0.0
	_input_clock = 0.0
	joined.emit(_my_id)


func _on_look_ack(msg: Dictionary) -> void:
	if msg.get("ok", false) == true:
		var kept := AvatarLook.clean(msg.get("look", {}))
		if not kept.is_empty():
			server_look = kept
			my_look = kept
			if roam:
				roam.set_own_look(kept)
		look_result.emit(true, kept)
	elif str(msg.get("reason", "")) == "rate":
		_look_due = true  # too soon: the next flush retries after the interval
		_last_look = Time.get_ticks_msec() / 1000.0
	else:
		_look_due = false
		my_look = server_look
		if roam:
			if server_look.is_empty():
				roam.clear_own_look()
			else:
				roam.set_own_look(server_look)
		look_result.emit(false, server_look)


func send_admin(action: String, fields := {}) -> void:
	if _phase != Phase.ACTIVE or not is_admin:
		return
	var msg := {"type": "admin", "action": action}
	if fields.has("id"):
		msg["id"] = int(fields["id"])
	if fields.has("text"):
		msg["text"] = _clean(str(fields["text"]), CHAT_MAX)
	if fields.has("name"):
		msg["name"] = str(fields["name"]).left(16)
	if fields.has("on"):
		msg["on"] = fields["on"] == true
	_send(msg)


func _on_interact() -> void:
	_send({"type": "interact"})


func _fail(reason: String) -> void:
	_teardown(true)
	disconnected.emit(reason)


func _teardown(close_socket: bool) -> void:
	_attempt += 1
	if _prebuilt:
		_prebuilt.queue_free()
		_prebuilt = null
	if _peer:
		if close_socket and _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_peer.close(1000, "bye")
		_peer = null
	if roam:
		roam.queue_free()
		roam = null
	_phase = Phase.IDLE
	_join_payload = ""
	_my_id = 0
	server_look = {}
	my_look = {}
	_look_due = false
	is_admin = false
	set_process(false)


func _exit_tree() -> void:
	_teardown(true)
