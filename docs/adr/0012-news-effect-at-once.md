# ADR-0012: Haberin etkisi haber anında, model geçiş anıyla değişir

- **Durum:** Kabul edildi. Canlı piyasa 2026-12-28 00.00 UTC'de (`LIVE_SCHEDULE`) yeni modele geçer; o ana kadar eski model geçerlidir.
- **Tarih:** 2026-12-23

## Bağlam
İlk modelde haber anında fiyat kımıldamıyor, etkinin yarısı 2 günde geliyordu. Haberi okuyup alan, 30 dakika gecikse bile ayda ortanca %30 dolayında kazanıyordu; bu, oyuncuya yanlış ders verir. Piyasa canlıdır: yayımlanmış fiyat değişemez, piyasa sıfırlanmaz (`genesis --force` yok), durum dosyasından devam ve drill bozulmaz (ADR-0003, 0004).

## Karar
- **Etki haber anında.** Etkinin yaklaşık %90'ı haberin ilk tick'indedir. Sonraki 60 dakikanın dalgalanması küçük ortalamalı ve belirsizdir. Söylenti etkisinin %70'i hemen gelir; 10 dakika - 24 saat sonra doğrulanır (10'da 7) ya da yalanlanıp geri alınır, beklenen değeri sıfırdır. Yalnız `long_term` haber 21 gün sürer. Temelli, büyük ve uzun vadeli şirket haberlerinin dörtte biri önceden hafifçe sızar, aynı boyda sahte hareketler de vardır.
- **Geriye bakış.** Haberler ve süren etkiler tohum ile zamanın saf fonksiyonudur. Motor her çalışmada 21 gün geriye ve 2 saat (saat yuvarlamasıyla 3) ileriye bakıp onları yeniden hesaplar; bekleyen etki durum dosyasına yazılmaz.
- **Geçiş anı.** Modeller sürümlüdür (`news_v2.py` > `MODELS`), `LIVE_SCHEDULE` hangi sürümün ne zaman başladığını söyler. O ana kadarki fiyatlar bayt bayt aynı kalır. Aşılan geçiş durum dosyasına (sürüm 3, `news_models`) yazılır.

## Sonuçlar
- Haberi ilk dakikada alanın küçük bir üstünlüğü kalır; 30 dakika sonra beklenen ek kazanç sıfırdır, komisyon yüzünden sık işlem zarar yazar. `test_news_edge.py` bunu 8 tohum × 46 günle denetler; on alım kuralının sınırları geniştir, küçük bir açığı yakalamaz.
- Tek günde %10'dan çok oynayan hisse 2,3 katına çıkar; zarar kes haberde tetiğin belirgin altından satabilir.
- Yayına giren sürümün sabitleri, şablon sırası ve bilanço formülü değişmez; ayar değişikliği yeni sürüm ve yeni geçiş anıdır (`docs/runbook.md` 15). Eski sürüm kodda kalır.
- Etki gücü, söylentinin sonucu, sızıntı ve sahte hareket yayımlanmaz. `news.json`'a yalnız `follow_up_of` ve yeni türler eklenir; şema sürümü 1 kalır.
- Dosyadaki gelecek veri (ADR-0006) daha değerli olur: sıçramalar anlık. Ligden önce çözülmelidir.

## Değerlendirilen alternatifler
- Etkinin yarısı anında, kalan yarısı kesin olarak sonra: haberden sonra almak kesin kazanç olur; ölçümde 10 saniyede alan ayda ortanca +%40 kazandı.
- Bekleyen etkileri durum dosyasında tutmak: durum büyür, bölünmüş çalışma = tek çalışma eşitliği ve eski yedekten dönüş kırılganlaşır.
- Yeni `genesis`: en basit geçiş, ama piyasa ve oyuncuların geçmişi sıfırlanır.
- Daha büyük fiyat gürültüsü (0,02): habersiz düşen hisse geri döner, "düşeni al" ayda 5-8 puan kazandırır.
