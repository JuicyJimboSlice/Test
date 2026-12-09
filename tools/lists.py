"""Saves CelesTrak's low-orbit group lists, and Starlink separately, keeping the site's copy of any list that can't be downloaded."""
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
for g in ["weather", "resource", "amateur", "iridium-NEXT", "globalstar", "orbcomm", "oneweb", "gps-ops", "galileo"]:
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

# Starlink is too large to share a file with the others.
star = None
for wait in (20, 60, 0):
    try:
        d = get("https://celestrak.org/NORAD/elements/gp.php?GROUP=starlink&FORMAT=json")
        if len(d) > 1000 and "MEAN_MOTION" in d[0]:
            star = [{k: s[k] for k in KEEP} for s in d]
        break
    except urllib.error.HTTPError as e:
        print("starlink answered", e.code)
        if e.code < 500: break
    except Exception as e:
        print("starlink", type(e).__name__)
    time.sleep(wait)
if star is None:
    try:
        star = get(os.environ["SITE"] + "/data/starlink.json"); print("starlink kept from the site")
    except Exception:
        star = None
if star:
    json.dump(star, open("web/data/starlink.json", "w"), separators=(",", ":"))
    print("starlink", len(star), "satellites,", os.path.getsize("web/data/starlink.json") // 1024, "KB")
