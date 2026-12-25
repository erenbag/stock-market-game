# ADR-0006: Gelecek veri dosyada, uygulama saate göre kırpar

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-15

## Bağlam
Sunucusuz yapıda (ADR-0001) motor fiyatı önceden yazar: dosyalar şimdiden 12-18 saat ileriye uzanır. Kullanıcı bu dosyaları açıp gelecek fiyatı okuyabilir. Ligler olmadığı sürece buna karşı kazanç yok (`plan.md` Kararlar #3).

## Karar
Gelecek veri dosyada durur. Uygulama, sunucu saatiyle düzeltilmiş saatine göre dosyayı kırpar ve yalnızca "şimdiye kadar"ı gösterir. "Şimdi"yi örtüşen mum kovası, tick'lerden yeniden kurulur; böylece kısmen tamamlanmış mum doğru görünür.

## Sonuçlar
- Tek oyunculu ilk sürümde risk kabul edilir; sızan gelecek fiyat yalnızca kendi oyununu bozar.
- Saat düzeltmesi gerekir: cihaz saati kaydırılırsa gelecek görünür (FR-03). Kaynak HTTP `Date` başlığıdır (`ServerClock`, Faz 4); sapma sınırı için aşağıdaki nota bak.
- **Not (2026-12-23, [#72](https://github.com/erenbag/stock-market-game/issues/72)):** saat farkına üst sınır konmaz. Defterin imleci (`market_cursor.applied_ms`) yayımlanmış son tick'i geçemez ve geri gitmez; ileri alınmış bir cihaz saati defteri ve Faz 6'da imleçle sayılacak seviye günlerini en çok yayımlanmış pencerelerin sonuna kadar (12-18 saat) ileri taşır ([`veri-modeli.md`](../veri-modeli.md) §7).
- Lig ya da sıralama gelirse bu karar yeniden açılır (2. aşama): o zaman gelecek veri dosyada tutulmaz, yeni ADR yazılır.
- Mum kovası yeniden kurulumu istemcide test edilir.

## Değerlendirilen alternatifler
- Her çalışmada yalnızca ~anlık veri: telefon çevrimdışıyken akış keser (FR-17, NFR-05).
- Sunucuda saate göre sunum: ADR-0001'e aykırı, sunucu gerektirir.
