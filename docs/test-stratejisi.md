# Test stratejisi

Bu doküman "neyi, hangi katmanda, ne zaman test ederiz" sorusuna cevap verir. Test-önce yöntemi `docs/surec.md`'de, her gereksinimin hangi teste bağlandığı `docs/gereksinimler.md` izlenebilirlik tablosundadır.

## Piramit
Alttan üste: çok, hızlı ve saf testler; üstte az, yavaş ve geniş testler.

| Katman | Motor (Python, `engine/tests`) | Uygulama (Dart, Faz 4-6) |
| --- | --- | --- |
| Birim (en çok) | Model, RNG, haber, bilanço, fon, durum (`test_model.py`, `test_rng.py` ...) | Alan modeli: `Portfolio`, `TradeService` |
| Özellik tabanlı | `hypothesis` (`test_properties.py`): mum OHLC sınırları, `merge_candles` birleşme, durum gidiş-dönüş | Faz 5: elle üretilmiş tablolar ya da `glados` |
| Deterministiklik | Altın test, bölünmüş çalışma = kesintisiz çalışma, 50 tohum × 1 yıl | Ortak yuvarlama vektörleri (ADR-0005) |
| Entegrasyon | CLI uçtan uca (`test_cli.py`, `test_publish.py`) | Gerçek SQLite ile veri katmanı: `docs/veri-modeli.md` §9 listesi (T-01...T-22); burada tekrar yazılmaz |
| Widget ve golden (az) | - | Figma ekranları, Faz 4 sonrası |
| Güvenlik | - | Supabase RLS testleri yerel Supabase CLI ile, Faz 7 |
| Elle (en az) | - | Cihaz denemesi, faz sonunda kontrol listesiyle |

## Test-önce kanıtı
Her görev raporunda RED komutu ve başarısız çıktısı bulunur; yoksa iş "Bitti" sayılmaz (`docs/surec.md` > Bitti tanımı). Hata düzeltmede önce hatayı yeniden üreten test yazılır. Mevcut doğru kodu koruyan testlerde (ör. özellik testleri) RED kanıtı mutasyonla alınır: korunan kod geçici bozulur, test başarısız olur, kod geri alınır.

## CI'da ne, ne zaman
- Her push ve pull request: `ruff`, motor + betik testlerinin tamamı (`slow` dahil), uygulama için `analyze` ve `test`.
- `slow` işareti yalnızca yerel hızlı döngü içindir: `pytest -m "not slow"`. CI hepsini çalıştırır.
- Kapsama: motor satır kapsaması her CI çalışmasında ölçülür; `--cov-fail-under=96` altına düşen PR kırmızı olur (ölçüm %98; eşik ölçümün 2 puan altı, hedef >= %90 sağlanıyor). Eşik yalnızca yukarı taşınır. Dart alan katmanı için Faz 5'te aynı kural.
- Kapsama tek başına kalite değildir: kritik kurallar (komisyon, zarar kes, temettü) için mutasyon denemesi her fazın incelemesinde elle yapılır.

## Kararsız (flaky) test politikası
Aralıklı kırılan test yeniden çalıştırılarak geçirilmez. Aynı gün `flaky` etiketli issue açılır; test ya düzeltilir (çoğu zaman gizli zaman, sıra ya da rastgelelik kaynağıdır) ya da kök neden bulunana dek `skip` + issue bağlantısıyla durdurulur. Özellik testi bir karşı örnek bulursa bu gerçek hata sayılır; örnek sabit bir test olarak eklenir.

## Test verisi kuralları
- Tohumlar ve zamanlar sabittir (`test-seed-...`, sabit `--now`); testte saat ya da ortam tohumu okunmaz.
- Gerçek şirket, kişi ya da veri kullanılmaz; yalnızca kurgusal evren.
- Gizli bilgi testte de yazılmaz; anahtarlar testte üretilir ya da açıkça sahte değerlerdir.
- `hypothesis` örnek sayısı küçük tutulur (`max_examples=100`, `deadline=None`); tüm paket süresi izlenir.
