class_name CityPan
extends RefCounted
## Прокатка камеры над городом: туда и обратно, с разгоном, плавным торможением и короткой остановкой.
## Чистая математика, время в секундах.

## Один проход: медленно, чтобы город полз, а не ехал.
const PASS_SECONDS: float = 110.0
const REST_SECONDS: float = 3.0
## Доля прохода на разгон и столько же на торможение.
const RAMP: float = 0.16


## Где камера: 0 — левый край, 1 — правый.
static func at(time: float) -> float:
	var leg: float = PASS_SECONDS + REST_SECONDS
	var t: float = fposmod(time, leg * 2.0)
	if t < leg:
		return ease_pass(t / PASS_SECONDS)
	return 1.0 - ease_pass((t - leg) / PASS_SECONDS)


## Путь при ровной скорости в середине и линейном разгоне по краям.
static func ease_pass(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	var top: float = 1.0 / (1.0 - RAMP)
	if u < RAMP:
		return top * u * u / (2.0 * RAMP)
	if u > 1.0 - RAMP:
		return 1.0 - top * (1.0 - u) * (1.0 - u) / (2.0 * RAMP)
	return top * (u - RAMP * 0.5)
