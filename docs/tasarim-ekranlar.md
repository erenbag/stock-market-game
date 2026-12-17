# Ekran tasarımları (Faz 4)

Onay: 2026-12-18 (kullanıcı). Figma: https://www.figma.com/design/521ZnTmIDNU3gGGPwVcMpL
("borsa-oyunu — Faz 4", bölüm "Faz 4 ekranları"). Çelişkide `docs/tasarim.md` esastır.

## Ekranlar (360×800 dp)

| Çerçeve | İçerik |
|---|---|
| 1 · Ofis | Seviye 1 "Ev masası" çizimi; monitör dokunma alanı (≈58,336 – 244×150); seviye çipi; alt sekmeler Ofis/Eğitim/Profil |
| 2 · Monitör › Piyasa | "← Ofis", nakit; satır: ad, kod, mini çizgi, fiyat, ▲▼ % |
| 3 · Monitör › Haber | "Haberler yakında" yer tutucusu (Faz 6) |
| 4 · Monitör › Portföy | Toplam değer = başlangıç nakdi; "henüz hissen yok" (Faz 5) |
| 5 · Hisse | Ad, kod · sektör, fiyat, bugünkü değişim, çizgi grafik, 1G/1H/1A/Tümü, soluk AL/SAT + "yakında", sağ üstte Haber |
| 6a · Eğitim | "Dersler yakında" |
| 6b · Profil | Seviye, dil, "Kurgusal piyasa · yatırım tavsiyesi değildir", sürüm satırı |
| 7 · Veri güncel değil | Piyasa + sarı bant (⚠ + son güncelleme saati), satırlar soluk |
| 8a · İlk açılış | Yükleniyor + yaklaşık indirme boyutu |
| 8b · İnternet yok | Önbellek yokken; "Tekrar dene" |

Bileşenler: `StockRow` (Up/Down), `TabBar` (Ofis/Eğitim/Profil), `MonitorHeader` (Piyasa/Haber/Portföy), `StaleBanner`.

## Belirteçler (`app/lib/ui/theme.dart`)

| Ad | Renk | Kullanım |
|---|---|---|
| bg | `#0F172A` | Zemin |
| surface | `#1E293B` | Başlık, kart, sekme çubuğu |
| surface-2 | `#334155` | Ayırıcı, seçili dönem |
| text | `#F1F5F9` | Ana metin |
| text-muted | `#94A3B8` | İkincil metin |
| up | `#4ADE80` | Yükseliş (her zaman ▲ ile) |
| down | `#F87171` | Düşüş (her zaman ▼ ile) |
| accent | `#38BDF8` | Bağlantı, seçili sekme |
| warning / on-warning | `#FBBF24` / `#1C1917` | Bayat veri bandı |

Kontrast (bg üzerinde): up ≈ 10,2:1, down ≈ 6,5:1, text-muted ≈ 7,0:1, accent ≈ 8,3:1; bant metni ≈ 10,5:1 — hepsi WCAG AA (4,5:1) üstünde.
Yazı tipi Roboto (Android varsayılanı): 12 açıklama, 14 gövde, 15 satır başlığı, 16 nakit, 20 başlık, 32 fiyat.

## Görsel

`app/assets/office/home_desk.png` (+ `2.0x`, `3.0x`): 360×736 dp, düz vektör, kurgusal; marka ya da logo yok.
Figma AI ile üretildi, Figma'da elle düzenlenebilir.
