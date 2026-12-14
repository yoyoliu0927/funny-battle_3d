extends Node
## 霧山楓燃專用音效；只讀取自己大關的素材，不調整共用音量或戰局邏輯。
## 播放器跟著戰局釋放；天氣平滑淡入淡出，重試、勝敗和暫停都有收音。

const SOUNDS := {
	"wind": preload("res://levels/liuchiyu/assets/audio/wind.wav"),
	"rain": preload("res://levels/liuchiyu/assets/audio/rain.wav"),
	"plane": preload("res://levels/liuchiyu/assets/audio/plane.wav"),
	"thunder": preload("res://levels/liuchiyu/assets/audio/thunder.wav"),
	"stone": preload("res://levels/liuchiyu/assets/audio/stone.wav"),
	"wood": preload("res://levels/liuchiyu/assets/audio/wood.wav"),
	"splash": preload("res://levels/liuchiyu/assets/audio/splash.wav"),
	"eruption": preload("res://levels/liuchiyu/assets/audio/eruption.wav"),
	"peck": preload("res://levels/liuchiyu/assets/audio/peck.wav"),
	"hurt": preload("res://levels/liuchiyu/assets/audio/hurt.wav"),
	"star": preload("res://levels/liuchiyu/assets/audio/star.wav"),
	"win": preload("res://levels/liuchiyu/assets/audio/win.wav"),
	"lose": preload("res://levels/liuchiyu/assets/audio/lose.wav"),
	"start": preload("res://levels/liuchiyu/assets/audio/start.wav"),
	"night": preload("res://levels/liuchiyu/assets/audio/night.wav"),
}
const LEVELS := {"thunder": -8.0, "stone": -10.0, "wood": -10.0, "splash": -13.0,
	"eruption": -12.0, "peck": -13.0, "hurt": -12.0, "star": -12.0,
	"win": -12.0, "lose": -14.0, "start": -14.0, "night": -16.0}

# 同一首曲子的兩種編曲，循環點已設在音檔匯入設定。切換戰局時只調音量，保留拍點。
const BREEZE := preload("res://levels/liuchiyu/assets/audio/maple_breeze.wav")
const FESTIVAL := preload("res://levels/liuchiyu/assets/audio/maple_festival.wav")
var _breeze: AudioStreamPlayer
var _festival: AudioStreamPlayer
var _music_mix := Vector2.ZERO
var _music_target := Vector2.ZERO

var _voices: Array[AudioStreamPlayer] = []
var _loops := {}
var _gains := {}
var _last := {}
var _next := 0
var _weather := ""
var _plane := false
var _was_paused := false

func _ready() -> void:
	# 暫停時仍能把自己的音效暫停，不影響其他大關和 Master bus。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_breeze = _music_player(BREEZE)
	_festival = _music_player(FESTIVAL)
	_breeze.play()
	_festival.play()
	for i in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for key in ["wind", "rain", "plane"]:
		var voice := AudioStreamPlayer.new()
		var clip := (SOUNDS[key] as AudioStreamWAV).duplicate() as AudioStreamWAV
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin = 0
		# 循環終點用取樣幀數，壓縮後的位元組數不能直接換算。
		clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
		voice.stream = clip
		voice.volume_db = -60.0
		add_child(voice)
		_loops[key] = voice
		_gains[key] = 0.0

func _music_player(track: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.stream = track
	player.volume_linear = 0.0
	add_child(player)
	return player

func set_music(phase: String, won: bool) -> void:
	match phase:
		"prepare":
			_music_target = Vector2(1, 0)
		"running":
			_music_target = Vector2(0, 1)
		"ended":
			# 勝利後還能吹倒枯樹、搭橋，留一點輕聲的配樂。
			_music_target = Vector2(0.35, 0) if won else Vector2.ZERO

func _fade_music(dt: float) -> void:
	if _music_mix == _music_target:
		return
	_music_mix = _music_mix.move_toward(_music_target, dt * 1.9)
	_breeze.volume_linear = _music_mix.x * db_to_linear(-16.0)
	_festival.volume_linear = _music_mix.y * db_to_linear(-15.0)

func play(key: String) -> void:
	if not SOUNDS.has(key) or _voices.is_empty() or get_tree().paused:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -10000)) < 120:
		return        # 同時撞到好幾個人、連點打雷不會疊出刺耳爆音
	_last[key] = now
	var voice: AudioStreamPlayer = _voices[_next]
	for candidate in _voices:
		if not candidate.playing:
			voice = candidate
			break
	_next = (_voices.find(voice) + 1) % _voices.size()
	voice.stop()
	voice.stream = SOUNDS[key]
	voice.volume_db = float(LEVELS.get(key, -14.0))
	voice.play()

func set_weather(key: String) -> void:
	_weather = key if key in ["wind", "rain"] else ""

func set_plane(on: bool) -> void:
	_plane = on

func reset() -> void:
	_weather = ""
	_plane = false
	_last.clear()
	for voice in _voices:
		voice.stop()
	for key in _loops:
		(_loops[key] as AudioStreamPlayer).stop()
		_gains[key] = 0.0

func _process(dt: float) -> void:
	var paused := get_tree().paused
	# 網頁版每次解除暫停都會重新啟動音效，只在暫停狀態改變時通知播放器。
	if paused != _was_paused:
		_was_paused = paused
		for voice in _voices:
			voice.stream_paused = paused
		for voice in _loops.values():
			voice.stream_paused = paused
	if paused:
		return
	_fade_music(dt)
	for key in _loops:
		var voice: AudioStreamPlayer = _loops[key]
		var active: bool = _plane if key == "plane" else _weather == key
		var gain := move_toward(float(_gains[key]), 1.0 if active else 0.0, dt * 5.0)
		_gains[key] = gain
		if gain > 0.001:
			voice.volume_db = linear_to_db(gain) + (-20.0 if key == "plane" else -16.0)
			if not voice.playing:
				voice.play()
		else:
			voice.stop()
