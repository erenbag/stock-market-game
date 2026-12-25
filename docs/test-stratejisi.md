# Test stratejisi

Bu doküman "neyi, hangi katmanda, ne zaman test ederiz" sorusuna cevap verir. Test-önce yöntemi `docs/surec.md`'de, her gereksinimin hangi teste bağlandığı `docs/gereksinimler.md` izlenebilirlik tablosundadır.

## Piramit
Alttan üste: çok, hızlı ve saf testler; üstte az, yavaş ve geniş testler.

| Katman | Motor (Python, `engine/tests`) | Uygulama (Dart, Faz 4-6) |
| --- | --- | --- |
| Birim (en çok) | Model, RNG, haber, bilanço, fon, durum (`test_model.py`, `test_rng.py` ...) | Para hesabı, piyasa olayları, portföy (`trade_math_test.dart`, `market_events_test.dart`, `portfolio_view_test.dart` ...) |
| Özellik tabanlı | `hypothesis` (`test_properties.py`): mum OHLC sınırları, `merge_candles` birleşme, durum gidiş-dönüş | Sabit tohumlu rastgele emir dizileri (`random_sequences_test.dart`, `random_visits_test.dart`; ortak üretici `test/support/random_market.dart`) |
| Dayanıklılık | - | Ayrı süreç yazarken öldürülür (`crash_test.dart`); göç ve göç öncesi yedek (`migration_test.dart`) |
| Deterministiklik | Altın test, bölünmüş çalışma = kesintisiz çalışma, 50 tohum × 1 yıl | Ortak yuvarlama vektörleri (ADR-0005) |
| İstatistik | `test_news_edge.py`: yeni haber modelinde basit kurallar kesin kazanç vermez (8 sabit tohum × 46 gün, dakikalık adım; piyasalar ayrı süreçlerde üretilir) | - |
| Entegrasyon | CLI uçtan uca (`test_cli.py`, `test_publish.py`) | Gerçek SQLite ile veri katmanı: `docs/veri-modeli.md` §9 listesi (T-01...T-36); burada tekrar yazılmaz |
| Widget ve golden (az) | - | Figma ekranları, Faz 4 sonrası |
| Güvenlik | - | Supabase RLS testleri: pgTAP (`supabase/tests/`), yerel veritabanında gerçek rol ve JWT ile |
| Elle (en az) | - | Cihaz denemesi, faz sonunda kontrol listesiyle |

## Test-önce kanıtı
Kural ve RED kanıtı (mutasyon dahil): [`surec.md`](surec.md).

## CI'da ne, ne zaman
- `main`'e her push ve her pull request: `ruff`, motor + betik testlerinin tamamı (`slow` dahil), uygulama için `gen-l10n` çıktısının güncel olduğu denetimi, drift çıktısı denetimi, `analyze` ve `test`; geçici yerel veritabanında Supabase RLS testleri (`supabase` işi; gerçek proje ve secret yok).
- `slow` işareti yalnızca yerel hızlı döngü içindir: `pytest -m "not slow"`. CI hepsini çalıştırır.
- Kapsama: motor satır kapsaması her CI çalışmasında ölçülür; `--cov-fail-under=96` altına düşen PR kırmızı olur (ölçüm %98; eşik ölçümün 2 puan altı, hedef >= %90 sağlanıyor). Eşik yalnızca yukarı taşınır. Uygulamada yalnız para kodu için eşik vardır: `scripts/check_dart_coverage.py`, `flutter test --coverage` raporundan `lib/domain/` (>= %96) ve `lib/data/ledger/` (>= %95) satır kapsamasını ayrı ayrı denetler; üretilen `*.g.dart` sayılmaz. Raporun, bir klasörün verisinin ya da hiçbir testin yüklemediği bir dosyanın eksik olması hatadır.
- Kapsama tek başına kalite değildir: kritik kurallar (komisyon, zarar kes, temettü) için mutasyon denemesi her fazın incelemesinde elle yapılır.

## Ölçüm derlemesi
Açılış süresi ve APK boyutu gibi ölçümler sürüm derlemesiyle yapılır. Yükleme anahtarı gerekmez; debug anahtarı açıkça istenir (`app/` içinde): `/c/dev/flutter/bin/flutter build apk --release -PdebugSigning=true`. Bayrak yoksa derleme yükleme anahtarını arar ([`guvenlik.md`](guvenlik.md) > Yükleme anahtarı). `flutter run --release` için de aynı bayrak verilir. CI sürüm derlemesi yapmaz.

## Kararsız (flaky) test politikası
Aralıklı kırılan test yeniden çalıştırılarak geçirilmez. Aynı gün `flaky` etiketli issue açılır; test ya düzeltilir (çoğu zaman gizli zaman, sıra ya da rastgelelik kaynağıdır) ya da kök neden bulunana dek `skip` + issue bağlantısıyla durdurulur. Özellik testi bir karşı örnek bulursa bu gerçek hata sayılır; örnek sabit bir test olarak eklenir.

## Test verisi kuralları
- Tohumlar ve zamanlar sabittir (`test-seed-...`, sabit `--now`); testte saat ya da ortam tohumu okunmaz.
- Gerçek şirket, kişi ya da veri kullanılmaz; yalnızca kurgusal evren.
- Gizli bilgi testte de yazılmaz; anahtarlar testte üretilir ya da açıkça sahte değerlerdir.
- `hypothesis` örnek sayısı küçük tutulur (`max_examples=100`, `deadline=None`); tüm paket süresi izlenir.
