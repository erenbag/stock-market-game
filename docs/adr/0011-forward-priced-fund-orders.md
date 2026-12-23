# ADR-0011: Fon emri bir sonraki günlük fiyattan gerçekleşir

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-23

## Bağlam
Fon fiyatı (NAV) günde bir üretilir (FR-06). Sektör fonu gün boyu fiyatı görünen hisseleri izler. Emir bilinen son NAV'dan gerçekleşseydi oyuncu 23:59'da dünkü fiyattan alıp 00:00'da risksiz kazanırdı; bu, seviye hedefini ve ligi bozar, yanlış ders verir.

## Karar
Alım ve satım emri, emirden sonraki ilk günlük NAV'dan (00:00 Türkiye) gerçekleşir. Emir o zamana kadar `fund_orders` tablosunda bekler ve iptal edilebilir; alım tutarı bloke edilir, satıştaki pay ikinci kez satılamaz. İşlem, NAV anıyla deftere yazılır.

## Sonuçlar
- Gerçek fonlardaki gibi: emir anında kesin fiyat ve pay bilinmez; ekran bunu ve gerçekleşme zamanını söyler.
- Ek tablo, bloke tutar hesabı ve uygulama açılışında emir gerçekleştirme gerekir (`veri-modeli.md` §6-§7).
- NAV anında yazılan işlem, defterde zamanın geri gitmesini de önler.

## Değerlendirilen alternatifler
- Bilinen son NAV'dan hemen: daha basit (`fund_orders` gerekmez), ama risksiz kazanç açığı kalır.
- NAV anından önce emir kesme saati: açığı tam kapatmaz, oyuncuya açıklaması daha zor.
