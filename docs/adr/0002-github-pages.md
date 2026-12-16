# ADR-0002: Barındırma GitHub Pages

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
Motor çıktısı (JSON dosyaları, ilk indirme ≤ 2 MB, NFR-04) ücretsiz, güvenilir ve CDN arkasında sunulmalı. Yayın zaten GitHub Actions'tan çıkıyor (ADR-0001).

## Karar
Dosyalar GitHub Pages'a yüklenir. Kayıt `plan.md` Kararlar #1.

## Sonuçlar
- Ek hesap veya anahtar gerekmez; yayın iş akışı aynı depoda kalır, yetkiler en az tutulur.
- Dosyalar herkese açıktır: içlerinde gizli bilgi bulunmaz (iç değerler, tohum yayımlanmaz; bkz. `docs/mimari.md` güven sınırı).
- Sürüm bütünlüğü: istemci `manifest` dosyasından pencereleri bulur; yarım yüklemeye karşı manifest en son yazılır.
- Kullanım sınırları ve koşullar GitHub'a bağlıdır; aşılırsa statik dosya sunumu başka bir barındırmaya taşınabilir, çünkü uygulama yalnızca bir taban adres bilir.

## Değerlendirilen alternatifler
- Cloudflare Pages / Netlify / Firebase Hosting: ek hesap ve gizli bilgi; şimdilik gereksiz.
- Bulut depolama kovası: ücretli olabilir, ek yetki yönetimi.
