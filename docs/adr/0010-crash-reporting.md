# ADR-0010: Çökme raporu yalnızca Google Play Console vitals

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-18

## Bağlam
Tek geliştirici, sürekli açık sunucu yok (ADR-0001). Kişisel veri en az olmalı (NFR-07) ve MASVS gizlilik maddeleri uygulamanın üçüncü tarafa veri göndermemesini ister. Çökmeleri yine de görmek gerekir. Faz 4'te uygulamanın kendi arka ucu yoktur; yalnızca imzalı statik dosyalar indirilir.

## Karar
Çökme ve ANR görünürlüğü yalnızca Google Play Console'daki Android vitals ile sağlanır. Üçüncü taraf SDK yok, uygulama içinde çökme toplama yok, kendi uç noktamız yok. Karar kullanıcı tarafından onaylandı (2026-12-18).

## Sonuçlar
- Ek bağımlılık, ek izin ve ek gizlilik metni yok; veri güvenliği formu basit kalır.
- Play dışı kurulumlardan (yan yükleme, emülatör) yığın izi gelmez; bu kurulumlarda hata ayıklama elle yapılır.
- Özel günlük, kullanıcı bağlamı ya da olay izi yok; yalnızca Play'in verdiği anonim yığın izi ve cihaz özeti görünür.
- Lig ve arka uç fazı (Supabase, ADR-0008) gelince yeniden değerlendirilir; o zaman yeni bir ADR yazılır.

## Değerlendirilen alternatifler
- Firebase Crashlytics: zengin rapor, ama Google SDK'sı, cihaz tanımlayıcıları ve gizlilik metni ekler; ADR-0008'in Firebase'den kaçınma gerekçesiyle de çelişir.
- Sentry (bulut ya da kendi barındırdığımız): iyi yığın izi, ama ek SDK, ağ çağrısı ve (kendi barındırmada) çalıştırılacak sunucu gerekir.
- Kendi uç noktamız: sunucu, kötüye kullanım koruması ve veri saklama yükü; ilk sürümde sunucu yok.
