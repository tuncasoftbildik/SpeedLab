import json, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from veri import L, desc
IOS = os.path.expanduser("~/SpeedLab/uretim/magaza-1.3.2")
AND = os.path.expanduser("~/SpeedLabAndroid/uretim/magaza-1.3.2")
URL = dict(marketingUrl="https://tuncasoftbildik.github.io/SpeedLab/",
           supportUrl="https://tuncasoftbildik.github.io/SpeedLab/support.html",
           privacyPolicyUrl="https://bot.tuncabildik.online/privacy/speedlab.html")
for k, d in L.items():
    ios = {"locale": d["ios_loc"], "name": d["name"], "subtitle": d["subtitle"],
           "keywords": d["keywords"], "promotionalText": d["promo"],
           "description": desc(d, "ios"), "whatsNew": d["whats_new"], **URL}
    play = {"language": d["play_loc"], "title": d["play_title"],
            "shortDescription": d["play_short"], "fullDescription": desc(d, "android"),
            "recentChanges": d["whats_new"]}
    for p, obj, loc in ((IOS, ios, d["ios_loc"]), (AND, play, d["play_loc"])):
        with open(f"{p}/{loc}.json", "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=False, indent=2); f.write("\n")
print("ok", len(L))
