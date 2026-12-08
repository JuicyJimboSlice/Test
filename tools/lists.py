"""Saves CelesTrak's polar, amateur and Iridium lists for the app, keeping the site's copy of any list that can't be downloaded."""
import json, os, sys, time, urllib.error, urllib.request

KEEP = ["OBJECT_NAME", "OBJECT_ID", "EPOCH", "MEAN_MOTION", "ECCENTRICITY", "INCLINATION", "RA_OF_ASC_NODE", "ARG_OF_PERICENTER",
        "MEAN_ANOMALY", "NORAD_CAT_ID", "BSTAR", "MEAN_MOTION_DOT", "MEAN_MOTION_DDOT"]
RADIO = [25544, 27607, 43017, 61781, 44909, 24278, 7530, 39444, 43803, 57166, 59051, 43013, 54234, 37849, 38771, 43689, 25338, 28654, 33591]

def get(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "DishSkyFinder/1.0"}), timeout=60))

try:
    old = get(os.environ["SITE"] + "/data/leo.json")
except Exception:
    old = {}
out = {}
for g in ["weather", "resource", "amateur", "iridium-NEXT"]:
    for wait in (15, 45, 0):
        try:
            d = get(f"https://celestrak.org/NORAD/elements/gp.php?GROUP={g}&FORMAT=json")
            if len(d) > 5 and "MEAN_MOTION" in d[0]:
                out[g] = [{k: s[k] for k in KEEP} for s in d]
            break
        except urllib.error.HTTPError as e:
            print(g, "answered", e.code)
            if e.code < 500: break  # 403 means wait for the next update, so don't ask again
        except Exception as e:
            print(g, type(e).__name__)
        time.sleep(wait)
    if g not in out and g in old:
        out[g] = old[g]; print(g, "kept from the site")
    print(g, len(out.get(g, [])), "satellites")
names = {s["NORAD_CAT_ID"]: s["OBJECT_NAME"] for l in out.values() for s in l}
for i in RADIO: print("radio", i, names.get(i, "not listed"))
if out: json.dump(out, open("web/data/leo.json", "w"), separators=(",", ":"))
