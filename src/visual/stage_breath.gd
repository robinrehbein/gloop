class_name StageBreath
extends RefCounted
## Lets a phase be built over many frames, so that the veil keeps moving. While nobody has opened it,
## `await StageBreath.pause()` returns at once and everything is built in one go, as tests expect.

## So long may one stretch of work take. Every frame costs time of its own, so not shorter.
const STRETCH_MS: int = 24
## On a slow device a frame costs far more than that. Then the work takes as long as a frame did, or the
## building would consist of nothing but pauses. Never longer than this, so that the bar keeps moving.
const STRETCH_MAX_MS: int = 300
## The bar is this full once everything has been loaded, the rest is the building.
const LOADED: float = 0.6

static var _open: bool = false
static var _last: int = 0
static var _stretch: int = STRETCH_MS
static var _start: int = 0
static var _show: Callable = Callable()
## The longest stretch without a frame since `open`, in ms.
static var longest: int = 0


static func open(show: Callable) -> void:
	_open = true
	_show = show
	_start = Time.get_ticks_msec()
	_last = _start
	_stretch = STRETCH_MS
	longest = 0


static func close() -> void:
	_open = false
	_show = Callable()


## Put between two pieces of work. Whoever calls it has to be awaited as well.
static func pause() -> void:
	if not _open or Time.get_ticks_msec() - _last < _stretch:
		return
	longest = maxi(longest, Time.get_ticks_msec() - _last)
	if _show.is_valid():
		# Nobody knows how much is left: quick at first, slower towards the end.
		_show.call(LOADED + (0.99 - LOADED) * (1.0 - exp(-float(Time.get_ticks_msec() - _start) / 900.0)))
	var before: int = Time.get_ticks_msec()
	await (Engine.get_main_loop() as SceneTree).process_frame
	_last = Time.get_ticks_msec()
	_stretch = stretch_after(_last - before)


## How long to work after a frame that took `frame_ms`.
static func stretch_after(frame_ms: int) -> int:
	return clampi(frame_ms, STRETCH_MS, STRETCH_MAX_MS)


## Waits for a job of the worker threads; behind the veil without blocking.
static func job(task: int) -> void:
	while _open and not WorkerThreadPool.is_task_completed(task):
		longest = maxi(longest, Time.get_ticks_msec() - _last)
		await (Engine.get_main_loop() as SceneTree).process_frame
		_last = Time.get_ticks_msec()
	WorkerThreadPool.wait_for_task_completion(task)
