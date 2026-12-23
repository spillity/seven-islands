// Dusk over the daylight colours in the game's data: darker and warmer, like
// the paint of the reel lane. Everything that is not a painted lane model or a
// vehicle goes through here once.
#ifndef DUSK_INC
#define DUSK_INC
uniform vec3 dusk = vec3(0.89, 0.73, 0.65);
uniform float dusk_depth = 1.22;

vec3 dusk_tint(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(dusk_depth)) * dusk;
}
#endif
