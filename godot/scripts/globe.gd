extends RefCounted
## Geodesic coordinates in metres. X is the pole; the route starts at +Y and goes toward -Z.
const R := 187.5
const DECK := 0.955

static func spot(distance: float, offset := 0.0) -> Vector3:
	var v := offset / R
	var u := distance / R
	return Vector3(sin(v), cos(v)*cos(u), -cos(v)*sin(u))

static func north(q: Vector3) -> Vector3:
	return Vector3(0,q.z,-q.y).normalized()

static func frame(q: Vector3, forward: Vector3) -> Basis:
	var right := forward.cross(q).normalized()
	return Basis(right, q, right.cross(q))

static func arc(a: Vector3, b: Vector3) -> float:
	return 2.0 * R * asin(clampf(a.distance_to(b)*0.5,0.0,1.0))

static func tween(a: float, b: float, rate: float, dt: float) -> float:
	return lerpf(a,b,1.0-exp(-rate*dt))

# Sum of the two tangent angles to the sphere. Keep a margin for the object's
# footprint and moving parts so even its highest point clears the skyline.
static func skyline(eye_radius:float, height:float, margin:float) -> float:
	var horizon=acos(R/maxf(eye_radius,R))
	var top=acos(R/(R+height))
	return cos(horizon+top+margin/R)
