#include "OrbitBridge.h"
#include "SGP4.h"
#include <cmath>
#include <cstring>

extern "C" void *dsf_orbit_new(double epoch, double bstar, double ndot, double nddot, double ecc, double argp, double incl, double ma, double n, double node) {
    elsetrec *s = new elsetrec;
    memset(s, 0, sizeof(elsetrec));
    SGP4Funcs::sgp4init(wgs72, 'i', "00000", epoch, bstar, ndot, nddot, ecc, argp, incl, ma, n, node, *s);
    if (s->error != 0) { delete s; return nullptr; }
    return s;
}
extern "C" void dsf_orbit_free(void *orbit) { delete static_cast<elsetrec *>(orbit); }
extern "C" int dsf_orbit_position(const void *orbit, double minutes, double *xyz) {
    elsetrec s = *static_cast<const elsetrec *>(orbit); // SGP4 writes to its record, so work on a copy
    double v[3];
    SGP4Funcs::sgp4(s, minutes, xyz, v);
    return s.error != 0 || !std::isfinite(xyz[0]) ? 1 : 0;
}
