## Online play by code needs Godot's webrtc-native extension (tools/fetch-webrtc.sh): it loads, and two peers in this
## process link and swap a message each way (their offer, answer and candidates passed directly, no server).
##   Godot --headless --path . -s tests/webrtc_test.gd
extends "res://tests/test_base.gd"

var _a := WebRTCPeerConnection.new()
var _b := WebRTCPeerConnection.new()


func _initialize() -> void:
	_check(Rendezvous.available(), "the WebRTC extension is there (tools/fetch-webrtc.sh)")
	if not Rendezvous.available():
		_finish()
		return
	_a.initialize({"iceServers": []})
	_b.initialize({"iceServers": []})
	var ca := _a.create_data_channel("game", {"negotiated": true, "id": 1})
	var cb := _b.create_data_channel("game", {"negotiated": true, "id": 1})
	_a.session_description_created.connect(func(t: String, sdp: String) -> void:
		_a.set_local_description(t, sdp)
		_b.set_remote_description(t, sdp))
	_b.session_description_created.connect(func(t: String, sdp: String) -> void:
		_b.set_local_description(t, sdp)
		_a.set_remote_description(t, sdp))
	_a.ice_candidate_created.connect(func(m: String, i: int, n: String) -> void: _b.add_ice_candidate(m, i, n))
	_b.ice_candidate_created.connect(func(m: String, i: int, n: String) -> void: _a.add_ice_candidate(m, i, n))
	_a.create_offer()
	_run.call_deferred(ca, cb)


func _run(ca: WebRTCDataChannel, cb: WebRTCDataChannel) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 10000 and (ca.get_ready_state() != WebRTCDataChannel.STATE_OPEN or cb.get_ready_state() != WebRTCDataChannel.STATE_OPEN):
		_a.poll()
		_b.poll()
		await process_frame
	_check(ca.get_ready_state() == WebRTCDataChannel.STATE_OPEN and cb.get_ready_state() == WebRTCDataChannel.STATE_OPEN, "two peers link")
	ca.put_packet("from a".to_utf8_buffer())
	cb.put_packet("from b".to_utf8_buffer())
	var got := {}
	start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 5000 and got.size() < 2:
		_a.poll()
		_b.poll()
		if cb.get_available_packet_count() > 0:
			got["b"] = cb.get_packet().get_string_from_utf8()
		if ca.get_available_packet_count() > 0:
			got["a"] = ca.get_packet().get_string_from_utf8()
		await process_frame
	_check(got.get("b") == "from a" and got.get("a") == "from b", "and swap a message each way: %s" % got)
	_a.close()
	_b.close()
	_finish()
