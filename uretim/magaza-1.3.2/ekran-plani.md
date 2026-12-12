# SpeedLab 1.3.2 ekran planı

Üretici: `kaynak/ekran.py` (ham ekranlar `kaynak/ham/` ve eski `uretim/magaza/`, Android için `~/SpeedLabAndroid/uretim/kontrol/`).
Reklam bandı kırpıldı, "Simulator WiFi" yazısı "Ev WiFi" / "Home WiFi" ile örtüldü. Pro ve abonelik geçmez.

## Hazır görseller
- iOS 6.9" (1320x2868): `ekran/tr/01-03.png` (TR arayüz), `ekran/en/01-04.png` (EN arayüz)
- Play (1080x1920): `~/SpeedLabAndroid/uretim/magaza-1.3.2/ekran/tr-TR/01-05.png`, `en-US/01-04.png`
  - tr-TR 01-04 İngilizce arayüzlü eski karelerden (Türkçe başlıkla); 05 Türkçe arayüz.

## Sıra ve başlıklar
1. Canlı test: tek dokunuşla ölçüm
2. Sonuç kartları: indirme, yükleme, ping, jitter ve ne işe yettiği
3. Geçmiş: grafik ve kayıtlar
4. (iOS) açık tema / (Play) WiFi sinyali dBm
5. (Play) sonuç paylaşım kartı

| Dil | 1 | 2 | 3 | 4 (WiFi) |
| --- | --- | --- | --- | --- |
| tr | Hızını tek dokunuşla ölç | Sonucun ne anlama geldiğini gör | Her test kayıt altında | WiFi sinyalini canlı izle |
| en | Test your speed in one tap | Know what your speed means | Every test, saved and charted | Watch your WiFi signal live |
| de | Speed mit einem Tipp testen | Verstehe dein Ergebnis | Jeder Test im Verlauf | WLAN-Signal live sehen |
| fr | Testez votre débit en un geste | Comprenez votre résultat | Chaque test enregistré | Suivez votre signal Wi-Fi en direct |
| es | Mide tu velocidad con un toque | Entiende tu resultado | Cada prueba, guardada | Mira tu señal WiFi en vivo |
| pt-BR | Teste sua velocidade com um toque | Entenda seu resultado | Cada teste salvo em gráfico | Veja seu sinal Wi-Fi ao vivo |
| ru | Измерьте скорость одним касанием | Поймите свой результат | Каждый тест в истории | Сигнал Wi-Fi в реальном времени |
| ar | اختبر سرعتك بلمسة واحدة | افهم ما تعنيه نتيجتك | كل اختبار محفوظ | تابع إشارة الواي فاي مباشرة |
| id | Tes kecepatan dengan sekali ketuk | Pahami arti hasilmu | Setiap tes tersimpan | Pantau sinyal WiFi secara langsung |
| ja | ワンタップで速度測定 | 結果の意味がすぐわかる | すべての測定を記録 | Wi-Fi信号をリアルタイム表示 |

Alt satırlar (tr/en): "İndirme, yükleme, ping ve jitter" / "Download, upload, ping and jitter";
"4K, görüntülü görüşme ve oyuna yeter mi?" / "Enough for 4K, video calls or gaming?";
"Günlük, haftalık ve aylık grafik" / "Daily, weekly and monthly trends".

## Eksikler
- Uygulama arayüzü yalnız TR/EN: diğer diller EN ekranlar + yerel başlıkla üretilmeli (ekran.py'ye dil eklemek yeter).
- Android için taze, Türkçe arayüzlü çekim yok (emülatör/Java yok); WiFi karesinde SSID boş ve konum izni bandı var.
- iOS WiFi Analiz ekranı simülatörde gerçek sinyal vermediği için yok; gerçek iPhone'dan çekilmeli.
- Simülatör değerleri gerçek ölçüm: ping 128 / jitter 119.8 yüksek görünüyor; gerçek cihazdan iyi bir ölçümle yenilenebilir.
