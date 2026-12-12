#!/usr/bin/env python3
"""SpeedLab 1.3.2 mağaza ekranları: ham ekran + başlık -> çerçeveli görsel.

iOS çıktısı 1320x2868 (6.9"), Android çıktısı 1080x1920 (9:16, Play oran sınırı 2:1).
Reklam bandı ("Test mode"/"Test Ad") kırpılır; "Simulator WiFi" yazısı ev ağı adıyla örtülür.
Çalıştır: python3 ekran.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

KOK = Path(__file__).resolve().parent
HAM = KOK / "ham"
IOS_ESKI = Path.home() / "SpeedLab/uretim/magaza"
AND_KONTROL = Path.home() / "SpeedLabAndroid/uretim/kontrol"
IOS_CIKIS = KOK.parent / "ekran"
AND_CIKIS = Path.home() / "SpeedLabAndroid/uretim/magaza-1.3.2/ekran"
SF = "/System/Library/Fonts/SFNS.ttf"


def font(boyut, agirlik="Bold"):
    f = ImageFont.truetype(SF, boyut)
    f.set_variation_by_name(agirlik)
    return f


def ortu(img, kutu, metin, hiza="sag", boyut=44):
    """Kutudaki yazıyı arka plan rengiyle silip yerine metin yaz."""
    x0, y0, x1, y1 = kutu
    renk = img.getpixel((x0 - 12, (y0 + y1) // 2))
    d = ImageDraw.Draw(img)
    d.rectangle(kutu, fill=renk)
    f = font(boyut, "Semibold")
    w = d.textlength(metin, font=f)
    x = x1 - w if hiza == "sag" else x0 + 4
    d.text((x, (y0 + y1) // 2), metin, font=f, fill=(255, 255, 255), anchor="lm")
    return img


def zemin(W, H):
    ust, alt = (10, 18, 48), (38, 18, 74)
    z = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(z)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(ust[i] + (alt[i] - ust[i]) * t) for i in range(3)))
    isik = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(isik).ellipse((-W * 0.3, H * 0.25, W * 1.3, H * 0.95), fill=(40, 200, 230, 55))
    isik = isik.filter(ImageFilter.GaussianBlur(W * 0.15))
    z = z.convert("RGBA")
    z.alpha_composite(isik)
    return z


def sar(d, metin, f, genislik):
    satirlar, s = [], ""
    for k in metin.split():
        aday = (s + " " + k).strip()
        if d.textlength(aday, font=f) <= genislik:
            s = aday
        else:
            satirlar.append(s)
            s = k
    satirlar.append(s)
    return satirlar


def kare(ham, baslik, alt, W, H, cikis):
    z = zemin(W, H)
    d = ImageDraw.Draw(z)
    fb, fa = font(int(W * 0.074)), font(int(W * 0.040), "Medium")
    y = int(H * 0.055)
    for s in sar(d, baslik, fb, W * 0.88):
        d.text((W / 2, y), s, font=fb, fill=(255, 255, 255), anchor="mt")
        y += int(W * 0.088)
    y += int(W * 0.012)
    for s in sar(d, alt, fa, W * 0.86):
        d.text((W / 2, y), s, font=fa, fill=(94, 231, 242), anchor="mt")
        y += int(W * 0.052)
    ust = y + int(W * 0.045)
    kutu_w, kutu_h = W * 0.80, H - ust - H * 0.035
    o = min(kutu_w / ham.width, kutu_h / ham.height)
    ekran = ham.convert("RGB").resize((int(ham.width * o), int(ham.height * o)), Image.LANCZOS)
    r = int(ekran.width * 0.075)
    maske = Image.new("L", ekran.size, 0)
    ImageDraw.Draw(maske).rounded_rectangle((0, 0, *ekran.size), r, fill=255)
    x = (W - ekran.width) // 2
    golge = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(golge).rounded_rectangle((x, ust + 20, x + ekran.width, ust + ekran.height + 20), r, fill=(0, 0, 0, 150))
    z.alpha_composite(golge.filter(ImageFilter.GaussianBlur(30)))
    z.paste(ekran, (x, ust), maske)
    ImageDraw.Draw(z).rounded_rectangle((x - 3, ust - 3, x + ekran.width + 3, ust + ekran.height + 3), r + 3,
                                        outline=(255, 255, 255, 70), width=5)
    cikis.parent.mkdir(parents=True, exist_ok=True)
    z.convert("RGB").save(cikis)
    print(cikis, z.size)


def ac(p):
    return Image.open(p).convert("RGB")


IOS_KES = 2610  # reklam bandının üstü


def ios():
    tr_kart = ortu(ac(HAM / "tr-kartlar.png"), (930, 1962, 1215, 2032), "Ev WiFi")
    en_kart = ortu(ac(HAM / "en-kartlar.png"), (930, 1962, 1215, 2032), "Home WiFi")
    en_gec = ortu(ac(IOS_ESKI / "en/3-gecmis.png"), (170, 1398, 460, 1452), "Home WiFi", hiza="sol", boyut=46)
    plan = {
        "tr": [
            (ac(HAM / "tr-canli.png").crop((0, 0, 1320, IOS_KES)), "Hızını tek dokunuşla ölç", "İndirme, yükleme, ping ve jitter"),
            (tr_kart.crop((0, 0, 1320, IOS_KES)), "Sonucun ne anlama geldiğini gör", "4K, görüntülü görüşme ve oyuna yeter mi?"),
            (ac(IOS_ESKI / "tr/3-gecmis.png"), "Her test kayıt altında", "Günlük, haftalık ve aylık grafik"),
        ],
        "en": [
            (ac(HAM / "en-canli.png").crop((0, 0, 1320, IOS_KES)), "Test your speed in one tap", "Download, upload, ping and jitter"),
            (en_kart.crop((0, 0, 1320, IOS_KES)), "Know what your speed means", "Enough for 4K, video calls or gaming?"),
            (en_gec, "Every test, saved and charted", "Daily, weekly and monthly trends"),
            (ac(IOS_ESKI / "acik/1-bos.png"), "Light or dark, your call", "Clean design, no account needed"),
        ],
    }
    for dil, liste in plan.items():
        for i, (img, b, a) in enumerate(liste, 1):
            kare(img, b, a, 1320, 2868, IOS_CIKIS / dil / f"{i:02d}.png")


def android():
    k = AND_KONTROL
    test = ac(k / "02-test.png").crop((0, 0, 1080, 2010))
    wifi = ac(k / "04-wifi.png").crop((0, 0, 1080, 1955))
    gec = ac(k / "05-gecmis.png")
    pay = ac(k / "06-paylasim.png")
    acik_tr = ac(k / "08b-turkce.png")
    plan = {
        "tr-TR": [
            (test, "Hızını tek dokunuşla ölç", "İndirme, yükleme, ping ve jitter"),
            (wifi, "WiFi sinyalini canlı izle", "dBm, bant ve kanal bilgisi"),
            (gec, "Her test kayıt altında", "Günlük, haftalık ve aylık grafik"),
            (pay, "Sonucunu paylaş", "Kare ya da hikâye formatında kart"),
            (acik_tr, "Açık ya da koyu tema", "Sade tasarım, hesap gerekmez"),
        ],
        "en-US": [
            (test, "Test your speed in one tap", "Download, upload, ping and jitter"),
            (wifi, "Watch your WiFi signal live", "dBm, band and channel info"),
            (gec, "Every test, saved and charted", "Daily, weekly and monthly trends"),
            (pay, "Share your result", "Square or story-size card"),
        ],
    }
    for dil, liste in plan.items():
        for i, (img, b, a) in enumerate(liste, 1):
            kare(img, b, a, 1080, 1920, AND_CIKIS / dil / f"{i:02d}.png")


if __name__ == "__main__":
    ios()
    android()
