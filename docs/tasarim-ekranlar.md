# Ekran tasarımları (Faz 4-7)

Onay: 2026-12-18 (kullanıcı). Figma: https://www.figma.com/design/521ZnTmIDNU3gGGPwVcMpL
("borsa-oyunu — Faz 4", bölüm "Faz 4 ekranları"). Çelişkide `docs/tasarim.md` esastır.

## Ekranlar (360×800 dp)

| Çerçeve | İçerik |
|---|---|
| 1 · Ofis | Seviye 1 "Ev masası" çizimi; monitör dokunma alanı (≈58,336 – 244×150); seviye çipi; alt sekmeler Ofis/Eğitim/Profil |
| 2 · Monitör › Piyasa | "← Ofis", nakit; satır: ad, kod, mini çizgi, fiyat, ▲▼ % |
| 3 · Monitör › Haber | "Haberler yakında" yer tutucusu (Faz 6) |
| 4 · Monitör › Portföy | Toplam değer = başlangıç nakdi; "henüz hissen yok" (Faz 5) |
| 5 · Hisse | Ad, kod · sektör, fiyat, bugünkü değişim, çizgi grafik, 1G/1H/1A/Tümü, AL/SAT (Faz 4'te soluk + "yakında"; Faz 5'ten beri 9 ve 10. çerçeveyi açar, hisse yoksa SAT kapalıdır), sağ üstte Haber |
| 6a · Eğitim | "Dersler yakında" |
| 6b · Profil | Seviye, dil, "Kurgusal piyasa · yatırım tavsiyesi değildir", sürüm satırı |
| 7 · Veri güncel değil | Piyasa + sarı bant (⚠ + son güncelleme saati), satırlar soluk |
| 8a · İlk açılış | Yükleniyor + yaklaşık indirme boyutu |
| 8b · İnternet yok | Önbellek yokken; "Tekrar dene" |

Bileşenler: `StockRow` (Up/Down), `TabBar` (Ofis/Eğitim/Profil), `MonitorHeader` (Piyasa/Haber/Portföy), `StaleBanner`.

## Faz 5 ekranları (360×800 dp)

Figma: aynı dosya, bölüm "Faz 5 ekranları". Durum: **çizildi 2026-12-23, onaylandı 2026-12-25**;
kullanıcının "beklemeden devam et" talimatıyla kod bu çizimlere göre yazılır, istenen değişiklik sonradan uygulanır.

| Çerçeve | İçerik |
|---|---|
| 9 · AL penceresi | Fiyat, eldeki adet; − / + / "En çok"; tutar, komisyon, toplam, işlem sonrası nakit; portföydeki pay ve çubuk |
| 10 · SAT penceresi | Fiyat, eldeki adet; − / + / "Tümü"; tutar, komisyon, eline geçecek, işlem sonrası nakit |
| 11 · Yoğunlaşma uyarısı | "Emin misin?", alım sonrası pay; "Vazgeç" / "Yine de al" |
| 12 · Sonuç mesajı | Gerçekleşen adet, fiyat ve toplam (istekten değil, sonuçtan) |
| 13 · İşlem kapalı | Neden bandı, kapalı düğme |
| 14 · Zarar kes penceresi | Tetik fiyatı, adet, şimdiki fiyattan uzaklık; notlar: daha aşağıdan satılabilir, uygulama kapalıyken de geçerli, tetiklenince en çok kaç adet satılır (yeni alım bu sayıyı artırmaz). Emir varsa (çizilmedi) pencere emri ve "Zarar kesi iptal et" düğmesini gösterir |
| 15 · Piyasa › Fon | Listenin üstünde Hisse / Fon seçimi; satır: ad, kod · Risk x/7, NAV (4 ondalık), son gün değişimi |
| 16 · Fon ekranı | NAV, son gün değişimi, 1H/1A/Tümü (günde tek fiyat olduğundan 1G yok), bekleyen emir kartı, AL/SAT |
| 17 · Fon emri penceresi | AL: tutar ve hızlı tutarlar, komisyon, ayrılacak nakit, yaklaşık pay. SAT (çizilmedi): pay, "Tümünü sat", yaklaşık tutar ve ele geçecek; geriye yarım kuruştan az değerde pay kalacaksa tamamı satılır ve pencere bunu söyler. İkisinde de gerçekleşme zamanı, telefonun saat dilimiyle |
| 18 · Portföy (dolu) | Toplam değer ve getiri, nakit, dağılım çubuğu, varlıklar (adet, ortalama maliyet, değer, kâr/zarar, portföydeki pay), hisse satırında "Zarar kes koy" ya da etkin emir ("Zarar kes ₺40,00 · 500 adet"); ikisi de zarar kes penceresini açar |
| 19 · Portföy (emirler, hareketler) | "Bekleyen fon emirleri" (fon ekranındaki kart, "Emri iptal et"), son 20 hareket. Çizimden fark: zarar kes burada değil hisse satırında görünür ve oradan iptal edilir |
| 20 · Portföy (boş) | Toplam değer, ilk alıma yönlendirme |

Monitör başlığında nakdin üstünde "Portföy ▲ %x · Nakit" yazar (`docs/tasarim.md` > Ekranlar ve akış).

## Faz 6 ekranları (360×800 dp)

Durum: **onaylandı 2026-12-25**. Figma çağrı sınırı dolduğu için ekranlar Figma yerine bir HTML sayfasında çizildi (sayfa depoda değildir). Çizimden sonra değişen: iki mumun da içi dolu. Ofis görselleri geçicidir.

| Çerçeve | İçerik |
|---|---|
| 21 · Monitör › Haber | Haber listesi; 3. çerçevedeki yer tutucunun yerini alır |
| 22 · Hissenin haberleri | Hisse ekranındaki Haber düğmesinden açılır |
| 23 · Ders listesi | Seviyelere bölünür, tamamlanma sayısı; 6a'nın yerini alır |
| 24 · Ders sayfası | Anlatım, örnek, mini görev, "Unutma: gerçek hayatta" |
| 25 · Pop-up | İlk karşılaşmada başlık ve tek cümle; "Dersi aç" / "Şimdi değil" |
| 26 · Seviye penceresi | `config/levels.json`'daki her şart için bir satır ve ilerleme: hedef tutar, gün, en büyük hisse payı, ders. Satır sayısı sabit değildir; şart eklenince liste uzar |
| 27 · Seviye atlama | Yeni unvan, ofis ve açılan araçlar |
| 28, 29 · Küçük ofis, büyük ofis | 2. ve 3. seviyenin arka planı; monitör alanı aynı yerde kalır |
| 30 · Kilitli araçlar | Kilit simgesi ve "2. seviyede açılır" |
| 31 · Mum grafiği | Çizgi / Mum seçimi (2. seviye) |
| 32 · Göstergeler | Ortalama ve RSI (3. seviye) |
| 33 · Değer tablosu | Piyasa'nın üçüncü bölümü: F/K, PD/DD (3. seviye) |

## Faz 7 ekranları (360×800 dp)

Durum: **çizildi 2026-12-25, kullanıcı onayı bekliyor**. Faz 6 gibi bir HTML sayfasında çizildi (sayfa depoda değildir). Kurallar: FR-13 ve FR-15 ([`gereksinimler.md`](gereksinimler.md)). Hesap ekranları (Bölüm C) çizilmedi.

| Çerçeve | İçerik |
|---|---|
| 34 · "Sen yokken" özeti | Yokluk süresi; portföyün değeri ve değişimi; yeni unvan (tek satır); en çok 5 hareket, fazlası "ve 2 hareket daha" ile Portföy'e; en çok 3 haber; "Portföyü aç" / "Tamam". Hareketsiz ve 31 günlük hâlleri de çizildi. İçerik kayar, düğmeler hep görünür; %200 yazıda alt alta |
| 35 · Bildirim | Altta 6 saniye: çalışan zarar kes, kapanan fon emri. Ofiste sekmelerin üstünde durur |
| 36 · İlk tur | Gerçek ekranın üst kısmında bir cümle ve "Turu geç": monitör, hisse listesi, AL, AL penceresi, "İlk hisseni aldın. Değeri Portföy'de." Dokunulacak yer çerçevelenir; hisse listesinde hiçbir hisse öne çıkarılmaz. %200 yazıda AL penceresi kutunun altında başlar |
| 37 · Misafir uyarısı | İlk işlemden sonra bir kez, işlemi olan eski defterde de; özetten önce gelir; tek düğme "Anladım" |
| 38 · Bozuk defter | İşlem kapalı bandında (13) ayrı metin ve "Yeniden başla"; ikinci soru "Vazgeç" / "Yeniden başla" |
| 39 · Piyasa sıfırlama | Yeni piyasa, 100.000 TL, unvan ve dersler duruyor; tek düğme "Başla" |
| 40 · Profil | 6b'nin yerini alır: Veri kartında misafir bilgisi kalıcı durur, Gizlilik satırı eklenir; hesap düğmesi yoktur |
| 41 · Gizlilik | Uygulama içi metin, internetsiz açılır; web adresi seçilebilir yazıdır |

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
