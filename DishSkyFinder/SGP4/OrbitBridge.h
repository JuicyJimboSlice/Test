// Plain C interface to Vallado's SGP4 so Swift can call it.
#ifndef OrbitBridge_h
#define OrbitBridge_h
#ifdef __cplusplus
extern "C" {
#endif
// Angles in radians, mean motion in radians/minute, epoch in days since 1949-12-31 00:00 UT. Returns NULL if the elements are invalid.
void *dsf_orbit_new(double epoch, double bstar, double ndot, double nddot, double ecc, double argp, double incl, double ma, double n, double node);
void dsf_orbit_free(void *orbit);
// Position in km, TEME frame. Returns 0 on success. Safe to call from several threads.
int dsf_orbit_position(const void *orbit, double minutes, double *xyz);
#ifdef __cplusplus
}
#endif
#endif
