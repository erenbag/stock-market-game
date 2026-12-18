# Erişilebilirlik elle kontrol listesi (TalkBack)

Otomatik testler `app/test/ui/accessibility_test.dart` içindedir (360×640 dp, yazı %200: taşma yok; dokunma hedefi ≥ 48 dp; etiketli dokunma hedefi; metin kontrastı). Bu liste cihazda elle doğrulanır (Faz 4, Görev 12). Sonuç sütunları cihazda doldurulur.

Hazırlık: Ayarlar > Erişilebilirlik > TalkBack açık; Ayarlar > Ekran > Yazı boyutu en büyük (ya da Görüntü boyutu büyük). Cihaz, sürüm ve tarih rapora yazılır.

| Ekran | Kontrol | Sonuç (G/K) | Not |
|---|---|---|---|
| Ofis | Odak sırası: seviye çipi, Monitör | | |
| Ofis | "Monitör, düğme" okunur; çift dokunuş monitörü açar | | |
| Ofis | Alt sekmeler (Ofis, Eğitim, Profil) seçili durumu söylenir | | |
| Monitör | Odak sırası: "← Ofis", nakit, sekmeler, liste | | |
| Monitör | Satır "Şirket, fiyat, yükseliş/düşüş yüzde" diye okunur; ▲▼ ayrıca okunmaz | | |
| Monitör | Haber ve Portföy sekmeleri okunur, boş durum metni anlaşılır | | |
| Hisse | Odak sırası: geri, Haber, ad, fiyat, değişim, grafik, dönem, AL/SAT | | |
| Hisse | Değişim "yükseliş %x" / "düşüş %x" diye okunur | | |
| Hisse | Grafik "Fiyat grafiği, 1G" diye okunur | | |
| Hisse | Dönem düğmeleri seçili durumu söyler | | |
| Hisse | AL ve SAT "Al, yakında" / "Sat, yakında" diye, devre dışı olarak okunur | | |
| Eğitim | "Dersler yakında" ve açıklama okunur | | |
| Profil | Seviye, Dil, Veri ve sürüm satırı sırayla okunur | | |
| Bayat bant | "Veri güncel değil · son güncelleme SS:DD" okunur | | |
| Boş durum | Başlık, açıklama ve "Tekrar dene" okunur; yenileme sürerken düğme devre dışı | | |
| Hepsi | Yazı %200: hiçbir ekranda taşma, kesilmiş fiyat yok; liste kaydırılır | | |
| Hepsi | Dikey ekran; yatay çevirme zorlansa da dikey kalır | G | A36, Android 17, 2026-12-18 (`user_rotation 1`) |

G: geçti, K: kaldı. Kalan madde için issue açılır.
