#!/usr/bin/env python3
"""SpeedLab 1.3.2 mağaza metni doğrulayıcı. Kullanım: python3 dogrula.py [klasör]
iOS json'larında (name/subtitle varsa) App Store, Play json'larında (title varsa) Play sınırları denetlenir."""
import json, re, sys, glob, os
d = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
YASAK = re.compile(r"\bpro\b|\bpremium|abonelik|subscription|\babo\b|suscripci[oó]n|assinatura|abonnement|подписк|اشتراك|langganan|サブスク", re.I)
IZINLI_YASAK_BAGLAM = re.compile(r"(no subscription|abonelik ya da hesap gerekmez|ohne abo|sin suscripción|sem assinatura|sans abonnement|без подписки|دون اشتراك|tanpa langganan|サブスク・アカウントは不要)", re.I)
hata = 0
def kontrol(ad, deger, sinir):
    global hata
    n = len(deger)
    durum = "OK " if n <= sinir else "AŞTI"
    if n > sinir: hata += 1
    return f"{ad}={n}/{sinir} {durum}"
def kelimeler(s): return {w for w in re.split(r"[\s&:,.\-–/·・＆：、()]+", s.lower()) if len(w) > 1}
for f in sorted(glob.glob(os.path.join(d, "*.json"))):
    j = json.load(open(f, encoding="utf-8"))
    satir = [os.path.basename(f)]
    if "subtitle" in j:
        satir += [kontrol("ad", j["name"], 30), kontrol("altbaşlık", j["subtitle"], 30),
                  kontrol("anahtar", j["keywords"], 100), kontrol("tanıtım", j["promotionalText"], 170),
                  kontrol("açıklama", j["description"], 4000), kontrol("yenilik", j["whatsNew"], 4000)]
        kw = j["keywords"]
        if re.search(r"\s,|,\s", kw) or kw != kw.strip():
            satir.append("HATA:virgül çevresinde boşluk"); hata += 1
        parca = [k.lower() for k in kw.split(",")]
        if len(parca) != len(set(parca)): satir.append("HATA:tekrarlı anahtar"); hata += 1
        baslik = kelimeler(j["name"]) | kelimeler(j["subtitle"])
        cakisan = [k for k in parca if k in baslik]
        if cakisan: satir.append(f"HATA:ad/altbaşlıkta zaten var {cakisan}"); hata += 1
        metin = " ".join([j["name"], j["subtitle"], j["promotionalText"], j["description"], j["whatsNew"]])
    else:
        satir += [kontrol("başlık", j["title"], 30), kontrol("kısa", j["shortDescription"], 80),
                  kontrol("uzun", j["fullDescription"], 4000), kontrol("yenilik", j["recentChanges"], 500)]
        metin = " ".join([j["title"], j["shortDescription"], j["fullDescription"], j["recentChanges"]])
    temiz = IZINLI_YASAK_BAGLAM.sub("", metin)
    if YASAK.search(temiz):
        satir.append(f"HATA:yasak sözcük '{YASAK.search(temiz).group(0)}'"); hata += 1
    if "Simulator" in metin: satir.append("HATA:Simulator"); hata += 1
    print("  ".join(satir))
print("SONUÇ:", "TEMİZ" if hata == 0 else f"{hata} HATA")
sys.exit(1 if hata else 0)
