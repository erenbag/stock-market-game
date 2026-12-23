# Erişilebilirlik elle kontrol listesi (TalkBack)

Otomatik testler `app/test/ui/accessibility_test.dart` içindedir (360×640 dp, yazı %200: taşma yok; dokunma hedefi ≥ 48 dp; etiketli dokunma hedefi; metin kontrastı). Bu liste cihazda elle doğrulanır (Faz 4, Görev 12). Sonuç sütunları cihazda doldurulur.

Hazırlık: Ayarlar > Erişilebilirlik > TalkBack açık; Ayarlar > Ekran > Yazı boyutu en büyük (ya da Görüntü boyutu büyük). Cihaz, sürüm ve tarih rapora yazılır.

| Ekran | Kontrol | Sonuç (G/K) | Not |
|---|---|---|---|
| Ofis | Odak sırası: seviye çipi, Monitör | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Ofis | "Monitör, düğme" okunur; çift dokunuş monitörü açar | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Ofis | Alt sekmeler (Ofis, Eğitim, Profil) seçili durumu söylenir | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Monitör | Odak sırası: "← Ofis", nakit, sekmeler, liste | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Monitör | Satır "Şirket, fiyat, yükseliş/düşüş yüzde" diye okunur; ▲▼ ayrıca okunmaz | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Monitör | Haber ve Portföy sekmeleri okunur, boş durum metni anlaşılır | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hisse | Odak sırası: geri, Haber, ad, fiyat, değişim, grafik, dönem, AL/SAT | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hisse | Değişim "yükseliş %x" / "düşüş %x" diye okunur | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hisse | Grafik "Fiyat grafiği, 1G" diye okunur | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hisse | Dönem düğmeleri seçili durumu söyler | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hisse | AL ve SAT "Al" / "Sat" diye okunur; hisse yoksa SAT devre dışı ve altında nedeni okunur | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: sıra ve etiketler uygun; SAT kapalıyken nedeninin okunması ayrıca denenmedi |
| AL / SAT penceresi | Odak sırası: başlık, kapat, fiyat ve eldeki adet, azalt, adet, artır, En çok / Tümü, tutarlar, düğme | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: AL penceresi uygun; SAT penceresi denenmedi |
| AL / SAT penceresi | Kapanma ya da ret nedeni çıkınca kendiliğinden okunur; sonuç mesajı okunur | | Faz 5, cihazda denenecek |
| AL / SAT penceresi | "Emin misin?" penceresi okunur; Vazgeç ve Yine de al çalışır | | Faz 5, cihazda denenecek |
| Monitör › Fon | Hisse / Fon seçimi seçili durumu söyler; satır "Fon, risk 7 üzerinden 3, fiyat, yükseliş/düşüş yüzde" diye okunur | G (emülatör) | Emülatör (API 37), TalkBack, 2026-12-23: listenin ilk satırları |
| Fon | Odak sırası: geri, ad, kod ve risk, fiyat, değişim, grafik, dönem, bekleyen emir, AL/SAT; "Emri iptal et" hangi emir olduğunu söyler | | Faz 5, cihazda denenecek |
| Fon emri penceresi | Tutar ya da pay, hızlı tutarlar, "En çok" ve "Tümünü sat" değeriyle okunur; tamamı satılacaksa not kendiliğinden okunur | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: sıra ve etiketler uygun; notun kendiliğinden okunması denenmedi |
| Monitör başlığı | "Portföy başlangıçtan beri yükseliş/düşüş yüzde, nakit" tek cümle okunur | | Faz 5, cihazda denenecek |
| Portföy | Toplam kartı tek öğe; varlık satırı "ad, adet, ortalama maliyet, değer, kâr/zarar, pay" diye okunur ve açılır; zarar kes düğmesi hangi hisse olduğunu söyler | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: sıra ve etiketler uygun; varlık satırının çift dokunuşla açılması ayrıca denenmedi |
| Portföy | Bekleyen emirde "Emri iptal et" fonu ve emri söyler; hareket satırı tek cümle okunur, nakde giren ve çıkan ayrılır | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: ilk harekete kadar gezildi, hareket satırı uygun; bekleyen emir ayrıca denenmedi |
| Zarar kes penceresi | Odak sırası: başlık, kapat, fiyat ve eldeki adet, fiyat, adet, uzaklık, notlar, düğme; ret nedeni ve sonuç kendiliğinden okunur | kısmen | Emülatör (API 37), TalkBack, 2026-12-23: sıra ve etiketler uygun, çift dokunuşla emir kondu; ret nedeninin ve sonucun kendiliğinden okunması denenmedi |
| İşlem kapalı bandı | Kayda ulaşılamıyorsa neden ve "Tekrar dene" okunur; deneme sürerken düğme devre dışı | | Faz 5, cihazda denenecek |
| Eğitim | "Dersler yakında" ve açıklama okunur | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Profil | Seviye, Dil, Veri ve sürüm satırı sırayla okunur | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Bayat bant | "Veri güncel değil · son güncelleme SS:DD" okunur | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Boş durum | Başlık, açıklama ve "Tekrar dene" okunur; yenileme sürerken düğme devre dışı | G | A36, Android 17, TalkBack (Google TTS, Türkçe), 2026-12-18 |
| Hepsi | Yazı %200: hiçbir ekranda taşma, kesilmiş fiyat yok; liste kaydırılır | G | Otomatik testte (`accessibility_test.dart`); cihazda en büyük yazı boyutu ayrıca denenmedi |
| Hepsi | Dikey ekran; yatay çevirme zorlansa da dikey kalır | G | A36, Android 17, 2026-12-18 (`user_rotation 1`) |
| Pencerelerin arkası | Karartılmış alan "Pencereyi kapat" diye okunur ve pencereyi kapatır | | Emülatör denemesinde "opaklık katmanı" okunuyordu; düzeltildi, otomatik testte (`accessibility_test.dart`, grup `the area behind`); TalkBack ile yeniden denenecek |
| Hepsi | En büyük ekran boyutu + yazı %200 (320 dp): sekme adları tam, ret nedeni klavye açıkken görünür | | Emülatör denemesinde kesiliyordu; düzeltildi, otomatik testte (`large_display_test.dart`); cihazda yeniden denenecek |

G: geçti, K: kaldı, kısmen: yalnız nottaki kısım denendi, kalanı telefonda denenecek. Kalan madde için issue açılır.
