# Faz 4: Flutter iskeleti — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Telefonda canlı akan piyasa görünsün: uygulama imzalı piyasa dosyalarını indirir ve doğrular, sunucu saatine göre 10 sn'de bir fiyatı ilerletir, ofis → monitör → hisse ekranlarında gösterir. İnternet kesilince son veriyle devam eder.

**Architecture:**
- Katmanlar `app/lib/` altında:
  - `data/`: indirme, doğrulama, disk önbelleği, saat.
  - `domain/`: saf Dart oynatıcı ve mum hesabı. Flutter'a bağımlı değil.
  - `ui/`: ekranlar.
- Veri akışı:
  1. `MarketRepository` canlı siteden `manifest.json` + `manifest.sig` indirir.
  2. `SiteVerifier` imzayı ve dosya özetlerini doğrular.
  3. Yeni dosyalar geçici klasöre iner, hepsi doğrulanınca önbellek atomik olarak yer değiştirir.
  4. Doğrulanamayan veri hiçbir zaman önbelleğe girmez.
- `ServerClock`, manifest yanıtının HTTP `Date` başlığından cihaz saati farkını bulur. "Şimdi" her yerde `ServerClock.now()`'dur.
- `MarketPlayback` "şimdi"ye göre tick fiyatını, değişimi ve grafik serisini verir. Gelecek kayıtları gösterilmez, "şimdi"yi içeren mum tick'lerden yeniden kurulur (ADR-0006).
- Durum yönetimi ek paket olmadan yapılır: `ChangeNotifier` + `ListenableBuilder`. Grafik `CustomPainter` ile çizilir, grafik kütüphanesi yok.
- Piyasa günü herkes için aynıdır: Türkiye saatiyle 00:00 (21:00 UTC). Motor günlük mumları bu sınıra hizalar (Görev 0); uygulama "günlük değişim"i bir önceki piyasa gününün kapanışına göre gösterir. Cihazın saat dilimi gün sınırını değiştirmez (FR-01: herkes aynı şeyi görür).
- Bu fazda yerel SQLite yok; portföy ve işlem Faz 5'te gelir.

**Tech Stack:**
- Flutter 3.50.3 (stable), Dart 3.14.
- Paketler: `http`, `crypto` (SHA-256), `cryptography` (Ed25519 doğrulama), `path_provider`, `package_info_plus`.
- Test: `flutter_test`, `integration_test`.
- Python motoru yalnızca test fikstürü üretmek için kullanılır.

**Spec:**
- `docs/tasarim.md` (Ekranlar ve akış).
- `docs/plan.md` > Faz 4 ve Çıktı dosyaları (şema v1 + uygulama sözleşmesi).
- `docs/gereksinimler.md`: FR-01, 03, 16, 17; NFR-01, 02, 03, 04, 09, 11, 12.
- `docs/guvenlik.md` (MASVS Faz 4), ADR-0006.
- Issue'lar: #26–#30, #48 (uygulama tarafı), #52, #53, #57.

## Global Constraints

- Fiyat telefonda üretilmez. Uygulama yalnızca dosyadaki tick, mum, haber ve fon değerlerini okur. İzin verilen tek hesap, tamamlanmış mumlardan ve tick'lerden "şimdi"ye kadar kısmi mum kurmaktır.
- Para kuruş tamsayıdır (`int`). Ekranda `42,10` biçimi (tr) kullanılır. `double` yalnızca yüzde değişimin gösteriminde ve grafik ölçeğinde kullanılır.
- Piyasa günü sınırı `config/game.json` > `market_day_start_utc_hour: 21` (Türkiye 00:00; Türkiye yaz saati uygulamaz). Günlük mum, günlük değişim ve fon NAV'ı bu sınırı kullanır; başka bir "gün" tanımı yazılmaz.
- Bütün zamanlar UTC epoch ms'dir, ekranda yerel saat gösterilir. "Şimdi" = `ServerClock.now()`. Kodda `DateTime.now()` yalnız `ServerClock` içinde geçer.
- Doğrulama kuralları motorla aynıdır (`engine/market_engine/signing.py`, `publish.py::verify_site`):
  - Ed25519 imza `manifest.json`'un ham baytları üzerindedir.
  - 14 küçük mertebeli açık anahtar kodlaması reddedilir.
  - `manifest.files` dosya başına SHA-256 hex taşır.
  - Yol izin listesi: `universe.json`, `news.json`, `corporate.json`, `funds.json`, `candles/(1m|1h|1d).json.gz`, `ticks/<rakam>.json.gz`.
  - `schema_version == 1`.
- Ağ ve platform:
  - Yalnızca `GameConfig.dataBaseUrl`'e, yalnızca HTTPS ile gidilir. Yönlendirme izlenmez.
  - Dosya başına sınır 50 MiB'dir (motorla aynı).
  - Android: `INTERNET` dışında izin yok, `usesCleartextTraffic="false"`.
  - Sürüm derlemesi hata ayıklamasız olur.
  - İstekte `User-Agent: stockgame/<sürüm>` gönderilir; kişisel veri ya da cihaz kimliği gönderilmez.
- Ekran metni ARB'dedir (`app_tr.arb` + `app_en.arb`), koda gömülmez. Şirket ve fon adları `universe.json`'dan gelir.
- Dikey ekran (NFR-11), monitöre geçiş ≤ 0,5 sn (NFR-01).
- Test-önce: her görev başarısız testle başlar, RED kanıtı rapora girer (`docs/surec.md`). Testte gerçek ağ ve gerçek saat yok: sahte `http.Client` ve sahte saat kullanılır.
- Test fikstürleri motordan üretilir ve commit'lenir. Tohum `test-seed-app-fixture-0001`'dir. İmza anahtarı açıkça test için, deterministik bir sahte anahtardır (adı `TEST-ONLY`); canlı anahtar asla kullanılmaz.
- Faz 3 süreci geçerlidir: issue başına iş, `Closes #N`, CHANGELOG ve Bitti tanımı.

## Review Focus

1. **Cihaz saati yanlış ya da elle değiştirilmiş.** Beklenen: fiyat sunucu saatine göre seçilir, saat 2 saat ilerideyken de doğru tick gösterilir. `Date` başlığı yoksa ya da bozuksa fark 0 kabul edilir ve bu bir bayrakla işaretlenir. Görev 3 testleri sabitler.
2. **Değiştirilmiş, yarım ya da Pages önbelleği yüzünden uyuşmayan indirme.** İmza yanlış, özet tutmuyor, dosya eksik ya da izin listesi dışı olabilir. Bu da 600 sn'lik CDN önbelleğinde olağandır. Beklenen: önbellek değişmez, önceki veriyle devam edilir, uygulama çökmez, bir sonraki denemede düzelir. Görev 2 ve 4 sabitler.
3. **Uygulama uzun süre kapalı ya da veri penceresi bitmiş.** Beklenen: son fiyatta durulur, "veri güncel değil" bandı çıkar, grafik çizilir, gelecek gösterilmez. Hiç önbellek yokken ve internet de yokken anlaşılır bir boş durum gösterilir. Görev 4, 5 ve 9 sabitler.
4. **Pencere ve gün sınırları.** Günlük değişim ve günlük mum gün sınırında (21:00 UTC) sıfırlanır; cihaz başka saat dilimindeyse de aynı değer görünür. Fiyat tam pencere başında, bitişinde (bir sonraki pencerenin 0. indeksi) ve iki pencere arasında doğru seçilir. Kısmi mum `h ≥ max(o,c)`, `l ≤ min(o,c)` kuralına uyar ve "şimdi"den sonraki tick'i içermez. Görev 5 sabitler.
5. **Büyük yazı ve küçük ekran.** Beklenen: yazı ölçeği %200'de 360×640 dp ekranda hiçbir ekranda taşma yok; yükseliş ve düşüş renkten başka ▲▼ simgesiyle de belirtilir. Görev 11 sabitler.

---

## Görevler

Sıra: önce motorda piyasa günü (Görev 0, ayrı küçük PR; birleşince piyasa yeniden başlatılır), sonra veri ve oynatıcı (Görev 1–5, ekran tasarımına bağlı değil), sonra Figma'da ekran tasarımı ve onay (Görev 6), sonra ekranlar (Görev 7–11), en son ölçüm ve kapanış (Görev 12–13).

### Task 0: Piyasa günü sınırı (motor, ayrı PR)

**Neden:** Günlük mumlar 00:00 UTC'de (Türkiye 03:00), fon NAV'ı 21:00 UTC'de (Türkiye 00:00) başlıyor: motorda iki ayrı "gün" var. Mum grafikleri, günlük değişim ve temettü dersleri tek ve anlaşılır bir günlük açılış/kapanış ister.

**Files:**
- Modify: `config/game.json` (`market_day_start_utc_hour: 21`), `engine/market_engine/config.py`, `scripts/sync_config.py` → `app/lib/config/game_config.g.dart` (`marketDayStartUtcHour`).
- Modify: `engine/market_engine/history.py` (günlük kova hizası), `engine/market_engine/publish.py` (ilerlerken günlük mum birleştirme), `engine/market_engine/funds.py` (`NAV_TIME_OF_DAY_MS` config'ten türer, değer değişmez).
- Test: `engine/tests/test_config.py`, `test_history.py`, `test_publish.py`, altın test dosyası (yeniden üretilir, gerekçesi commit mesajında).
- Doc: `docs/plan.md` (Çıktı dosyaları: "günlük mum 21:00 UTC'de (Türkiye 00:00) başlar"), `docs/runbook.md` (piyasa sıfırlama notu), `CHANGELOG.md`.

**Interfaces — Produces:** `GameConfig.market_day_start_utc_hour: int` (0–23), `market_day_start_ms(t_ms) -> int` (t'yi içeren piyasa gününün başı). Dart: `GameConfig.marketDayStartUtcHour`.

- [ ] Başarısız testler:
  - `candles/1d` her mumun `t_ms % DAY_MS == 21·HOUR_MS`; bölünmüş ilerleme = kesintisiz ilerleme (mevcut test yeni hizayla).
  - `market_day_start_ms`: 20:59:59.999 UTC bir önceki güne, 21:00:00.000 UTC yeni güne düşer.
  - Fon NAV anı `market_day_start_utc_hour`'dan türer ve 21:00 UTC olarak kalır (fon çıktısı bayt bayt değişmez).
  - Config: 0–23 dışı ya da tam sayı olmayan değer `ValueError`; `sync_config` yeni alanı Dart'a yazar.
- [ ] Uygula. Altın test yeni hizayla yeniden üretilir; değişen tek şeyin `candles/1d.json.gz` olduğu testte doğrulanır.
- [ ] Doğrulama: motor testleri + kapsama, ruff, `sync_config --check`, `flutter analyze`.
- [ ] Commit: `feat(engine): align daily candles to the market day (00:00 Istanbul)`; ayrı dal ve PR, `main`'e birleşir.
- [ ] **Birleştikten sonra (kullanıcı onayıyla):** canlı piyasa yeni hizayla yeniden başlatılır: `gh workflow run genesis.yml --ref main -f launch=<sonraki 00/06/12/18 UTC> -f confirm=GENESIS-FORCE -f force=true`, ardından `check` ve `drill` (runbook 14 adımları). Henüz oyuncu olmadığı için veri kaybı yok.

### Task 1: Bağımlılıklar, Android sertleştirme ve test fikstürleri

**Files:**
- Modify: `app/pubspec.yaml`, `app/android/app/src/main/AndroidManifest.xml`.
- Create: `scripts/make_app_fixtures.py`, `app/test/fixtures/site/**` (üretilir), `app/test/support/fixture_site.dart`.
- Test: `scripts/tests/test_make_app_fixtures.py`, `app/test/platform_config_test.dart`.

**Interfaces — Produces:**
- `app/test/fixtures/site/` dosyaları:
  - Motorun `genesis --history-days 3` + `advance` çıktısı, fikstür anahtarıyla imzalı.
  - `--launch 2027-01-01T00:00:00Z`, `--now 2027-01-01T06:30:00Z`.
  - `fixture.json`: `{public_key, launch_ms, now_ms, small_order_keys: [base64 ×14]}`. `small_order_keys` motorun `signing._SMALL_ORDER` kümesinden yazılır; Dart tarafı aynı listeyi kullanır.
- `FixtureSite.load() -> Map<String, Uint8List>` (göreli yol → bayt) ve `FixtureSite.publicKey`, `FixtureSite.nowMs`.

- [ ] Başarısız testler:
  - `test_make_app_fixtures.py::test_regenerating_fixtures_is_byte_identical`: betik geçici klasöre üretir, commit'li klasörle bayt bayt aynıdır (motor değişip fikstür eskirse CI kırmızı olur).
  - `::test_fixture_key_is_marked_test_only`: anahtar metni `TEST-ONLY` içeren sabit bir tohumdan türer; `config/game.json`'daki canlı anahtara eşit değildir.
  - `::test_fixture_verifies_with_engine`: `verify_site(out, public_key)` geçer.
  - `platform_config_test.dart`: `AndroidManifest.xml` `INTERNET` dışında `uses-permission` içermez ve `android:usesCleartextTraffic="false"` taşır; `GameConfig.dataBaseUrl` `https://` ile başlar.
- [ ] `pubspec.yaml`:
  - `dependencies`'e şunlar eklenir: `http`, `crypto`, `cryptography`, `path_provider`, `package_info_plus` (görev anındaki en son kararlı sürüm, `^` ile).
  - `dev_dependencies`'e `integration_test` (sdk) eklenir.
  - `flutter pub get` temiz olmalı.
- [ ] Manifeste `INTERNET` izni ve `usesCleartextTraffic="false"` eklenir.
- [ ] Doğrulama:
  - `engine/.venv/Scripts/python -m pytest scripts/tests -q`
  - `app/` içinde `/c/dev/flutter/bin/flutter analyze` ve `flutter test`
  - Beklenen: hepsi yeşil.
- [ ] Commit: `test(app): add signed engine fixtures and platform hardening`.

### Task 2: Şema modelleri ve imza doğrulayıcı (#48)

**Files:**
- Create: `app/lib/data/schema.dart`, `app/lib/data/site_verifier.dart`.
- Test: `app/test/data/schema_test.dart`, `app/test/data/site_verifier_test.dart`.

**Interfaces — Produces:**
- `Manifest` (`schemaVersion`, `generatedAtMs`, `tickSeconds`, `windows: List<TickWindowRef{startMs,endMs,path}>`, `files: Map<String,String>`).
- `Universe` (`sectors`, `companies: List<Company{id,name,sectorId}>`, `funds`).
- `TickWindow` (`startMs`, `stepMs`, `prices: Map<String, List<int>>`).
- `Candles` (`Map<String, List<Candle{tMs,o,h,l,c}>>`).
- `NewsItem` (`id,timeMs,kind,templateId,companyId,sectorId,params`).
- `FundNav` (`Map<String, List<(int dayMs, int navE4)>>`).
- Her biri `fromJson(Object?)` ile kurulur. Biçim hatasında `SchemaException(String)` fırlatır. Bilinmeyen ek alanlar yok sayılır (ileriye uyumlu).
- `SiteVerifier(String publicKeyBase64)` ve `Future<Manifest> verifyManifest(Uint8List manifestBytes, Uint8List sigBytes)`: imza ve şema denetlenir.
- `void verifyFile(Manifest m, String path, Uint8List bytes)`: izin listesi, listede olma, SHA-256.
- Hata olursa `IntegrityException(String)` fırlatılır.
- Gzip açma `gunzipJson(Uint8List) -> Object?` (dart:io `gzip`), açılmış boyut sınırı 50 MiB.

- [ ] Başarısız testler (fikstürle):
  - Fikstür manifesti ve bütün dosyaları doğrulanır ve modele dönüşür. `Universe.companies.length == 20`; her tick penceresinde her şirketin fiyat dizisi `(endMs-startMs)/stepMs` uzunluğundadır.
  - Manifestte tek bayt değişirse `IntegrityException`; imzada tek bayt değişirse `IntegrityException`; bozuk base64 imza da `IntegrityException`.
  - `small_order_keys`'teki her anahtarla `SiteVerifier` kurulamaz (`IntegrityException`). Tamamı sıfır anahtar da bunlardandır.
  - Dosyada tek bayt değişirse, manifestte olmayan yol, izin listesi dışı yol (`../x`, `ticks/a.json.gz`, `index.html`) ya da eksik dosya varsa `IntegrityException`.
  - `schema_version: 2` → `SchemaException`; fiyat dizisinde negatif ya da `int` olmayan değer → `SchemaException`; mumda `l > min(o,c)` → `SchemaException`.
- [ ] Uygula. Ed25519 doğrulaması `cryptography` paketinin `Ed25519().verify` ile yapılır; küçük mertebe listesi `fixture.json` ile aynı 14 değerdir (sabit liste, testte fikstürle karşılaştırılır).
- [ ] `flutter test test/data` yeşil, `flutter analyze` temiz.
- [ ] Commit: `feat(app): verify signed market files and parse schema v1 (Refs #48)`.

### Task 3: ServerClock

**Files:** Create `app/lib/data/server_clock.dart`. Test: `app/test/data/server_clock_test.dart`.

**Interfaces — Produces:**
- `ServerClock({int Function() deviceNowMs})`.
- `void updateFromDateHeader(String? httpDate, int receivedAtDeviceMs)`.
- `int nowMs()` (cihaz + fark).
- `int offsetMs`, `bool synced`.
- `Map toJson()` / `ServerClock.fromJson` (fark önbellekte saklanır, çevrimdışı açılışta kullanılır).

- [ ] Başarısız testler:
  - Cihaz saati 2 saat ileride, `Date` doğru: `nowMs()` sunucu saatine ±1000 ms içinde eşit olur.
  - `Date` yok ya da ayrıştırılamıyor: fark değişmez, `synced == false`.
  - Kaydedilen fark geri yüklenir ve yeni `Date` gelince güncellenir.
  - `Date` saniye çözünürlüklü olduğundan +500 ms orta nokta düzeltmesi yapılır; test 1,0 s ve 1,9 s gecikmeyle sınırı sabitler.
- [ ] `HttpDate.parse` (dart:io) ile uygula.
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): add ServerClock from HTTP Date (Refs #26)`.

### Task 4: MarketRepository ve disk önbelleği (#26, #30 veri tarafı)

**Files:** Create `app/lib/data/market_repository.dart`, `app/lib/data/market_snapshot.dart`. Test: `app/test/data/market_repository_test.dart`.

**Interfaces:**
- Consumes: `SiteVerifier`, `ServerClock`, şema modelleri (Görev 2–3).
- Produces:
  - `MarketRepository({required http.Client client, required Directory cacheDir, required SiteVerifier verifier, required ServerClock clock, Uri? baseUrl})`.
  - `Future<MarketSnapshot?> loadCached()`.
  - `Future<RefreshResult> refresh()`. `RefreshResult` şunlardan biridir: `updated`, `unchanged`, `failed(String reason)`.
  - `int bytesDownloaded` (NFR-04 sayacı).
- `MarketSnapshot` alanları: `manifest`, `universe`, `windows: List<TickWindow>`, `candles1m`, `candles1h`, `candles1d`, `news`, `funds`.

**Davranış:**
- Önbellek düzeni `cacheDir/market/current/` altında manifestle aynıdır; ayrıca `clock.json` tutulur.
- `refresh()` adımları:
  1. manifest + sig indirilir ve doğrulanır.
  2. Önbellekte aynı SHA-256'ya sahip dosya varsa yeniden kullanılır.
  3. Yalnızca değişen dosyalar indirilir.
  4. Hepsi `cacheDir/market/staging-<rastgele>/` altına yazılıp doğrulanır.
  5. Eski `current` → `previous` olur, `staging` → `current` olur (`rename`), sonra `previous` silinir.
- Herhangi bir hata `failed` döner; `current` hiç değişmez.
- HTTP:
  - 3xx yönlendirme izlenmez (hata).
  - Yanıt 200 değilse hata.
  - Gövde 50 MiB'i aşarsa hata.
  - Her istekte zaman aşımı 20 sn.

- [ ] Başarısız testler (sahte `http.Client`, fikstür sitesiyle; `MockClient` `package:http/testing.dart`):
  - Boş önbellek + `refresh()` → `updated`; `loadCached()` aynı anlık görüntüyü verir; `bytesDownloaded` fikstür dosyalarının toplam boyutuna eşittir.
  - İkinci `refresh()` aynı manifestle → `unchanged`, yalnız manifest + sig indirilir.
  - Yeni pencere eklenmiş manifest: yalnız yeni ve değişen dosyalar indirilir.
  - Dosya özeti tutmuyor (CDN önbellek durumu), 404, 500, yönlendirme, zaman aşımı, imza bozuk: hepsi `failed`, `current` bayt bayt aynı kalır.
  - `staging` yazımı ortasında hata (sahte dosya sistemi ya da sahte istemcinin istisna atması): `current` sağlam kalır, yarım kalmış `staging-*` klasörleri bir sonraki `refresh()` başında temizlenir.
  - Manifest yanıtındaki `Date` başlığı `ServerClock`'u günceller ve `clock.json`'a yazılır.
  - `User-Agent` `stockgame/` ile başlar; istek URL'leri yalnız `baseUrl` altındadır.
- [ ] Uygula.
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): add verified market repository with atomic disk cache (Closes #26)`.

### Task 5: MarketPlayback ve mum serisi (#27)

**Files:** Create `app/lib/domain/market_playback.dart`, `app/lib/domain/chart_series.dart`, `app/lib/domain/money.dart`. Test: `app/test/domain/market_playback_test.dart`, `chart_series_test.dart`, `money_test.dart`.

**Interfaces — Produces:**
- `MarketPlayback(MarketSnapshot s)`:
  - `int? priceAt(String companyId, int nowMs)`.
  - `PlaybackStatus status(int nowMs)` — `live` ya da `stale` (`nowMs ≥ son pencerenin endMs` ise stale).
  - `int? changeTodayBp(String companyId, int nowMs)`: baz puan (1 bp = %0,01); referans, bir önceki piyasa gününün kapanışıdır (`candles1d`'de `nowMs`'in gününden önceki son mumun `c` değeri). Gün sınırı `GameConfig.marketDayStartUtcHour`.
  - `int marketDayStartMs(int nowMs)`: motordaki `market_day_start_ms` ile aynı kural.
- `ChartSeries.build(MarketSnapshot s, String companyId, ChartPeriod p, int nowMs) -> List<Candle>`.
  - `ChartPeriod`: `day` (1m, 24 sa), `week` (1h, 7 gün), `month` (1h, 30 gün), `all` (1d).
  - Seçilen dosyadaki `tMs + kova ≤ nowMs` olan tamamlanmış mumlar alınır.
  - "Şimdi"yi içeren kova, kova başından `nowMs`'e kadarki tick'lerden kurulur. `day`/`week`/`month` için böyle; `all` için piyasa gününün (21:00 UTC'den itibaren) tamamlanmış 1h mumları + son saat tick'lerden kurulur.
- `Ticker` (`ChangeNotifier`): `tickSeconds` sınırına hizalı olarak (`nowMs` 10 000'in katına geçince) `notifyListeners()` çağırır; sahte zamanlayıcıyla test edilebilir.
- `formatKurus(int kurus, String locale) -> String`: `4210` → `42,10` (tr), `42.10` (en). Binlik ayırıcı: `100000000` → `1.000.000,00`.
- `formatBp(int bp)`: `310` → `%3,10`; işaret ve ▲▼ simgesi UI'da eklenir.

- [ ] Başarısız testler (fikstür + elle kurulmuş küçük pencereler):
  - `priceAt` pencere başında `prices[0]`, `start+step−1`'de hâlâ `prices[0]`, `start+step`'te `prices[1]`. Bir pencerenin son anından sonraki ms bir sonraki pencerenin 0. indeksidir. İlk pencereden önce → `null`. Son pencere bitince → son fiyat ve `status == stale`.
  - Bilinmeyen şirket → `null`, istisna yok.
  - Kısmi mum: `o` kova başındaki tick'tir, `c` `nowMs`'teki tick'tir, `h`/`l` aradaki uçlardır. `nowMs`'ten sonraki tick'ler dahil edilmez; aynı kovanın dosyadaki (geleceği içeren) mumu kullanılmaz.
  - Her dönem için: `nowMs`'ten sonra `tMs`'li mum yok, mumlar artan ve tekrarsız, OHLC kuralı tutuyor.
  - `changeTodayBp` fikstürde elle hesaplanan değere eşittir; 20:59:59 UTC'de eski günün, 21:00:00 UTC'de yeni günün referansını kullanır.
  - `marketDayStartMs` motorla aynı sonucu verir (fikstürdeki `candles/1d` mumlarının `tMs` değerleriyle karşılaştırılır).
  - `Ticker` 10 sn sınırında bir kez bildirir, sınır dışında bildirmez.
  - `formatKurus` ve `formatBp` tablo testleri (0, 1, 99, 100, 4210, negatif bp, 1.000.000,00).
- [ ] Uygula. Saf Dart, Flutter içe aktarımı yok (`Ticker` hariç, o yalnız `foundation`).
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): add market playback, chart series and money formatting (Closes #27)`.

### Task 6: Ekran tasarımı Figma'da (onay kapısı)

**Files:**
- Figma dosyası "borsa-oyunu — Faz 4".
- Create: `app/assets/office/home_desk.png` (@1x/@2x/@3x), `app/lib/ui/theme.dart` (yalnız renk ve yazı belirteçleri). Modify: `app/pubspec.yaml` (assets).
- Kayıt: `docs/tasarim-ekranlar.md` (Figma bağlantısı, ekran listesi, belirteç tablosu).

**İçerik:**
- 360×800 dp çerçeveler:
  1. Ofis (seviye 1 "Ev masası" çizimi, monitör dokunma alanı işaretli; alt sekmeler Ofis/Eğitim/Profil).
  2. Monitör > Piyasa (başlıkta "← Ofis", nakit, liste: ad, fiyat, ▲▼ %, mini çizgi).
  3. Monitör > Haber (Faz 6'ya kadar yer tutucu).
  4. Monitör > Portföy (Faz 5'e kadar yalnız başlangıç nakdi).
  5. Hisse ekranı (ad, fiyat, değişim, grafik, 1G/1H/1A/Tümü, pasif AL/SAT, sağ üstte Haber).
  6. Eğitim (yer tutucu) ve Profil (sürüm satırı).
  7. "Veri güncel değil" bandı.
  8. İlk açılış ve internet yokken boş durum.
- Yükseliş/düşüş renkleri WCAG AA kontrastında olur ve her zaman ▲▼ ile birlikte kullanılır.
- Ofis çizimi düz vektör, kurgusal öğelerden oluşur; gerçek marka ya da logo içermez.

- [ ] Çerçeveler Figma'da kurulur, ekran görüntüleri ve bağlantı kullanıcıya sunulur.
- [ ] **Kapı:** kullanıcı onay verir ya da değişiklik ister. Onaysız Görev 7'ye geçilmez.
- [ ] Onaydan sonra ofis görseli dışa aktarılır, belirteçler `theme.dart`'a yazılır, `docs/tasarim-ekranlar.md` yazılır.
- [ ] `flutter analyze` temiz.
- [ ] Commit: `docs(app): record approved phase 4 screen designs and theme tokens`.

### Task 7: Uygulama kabuğu: sekmeler, ofis, monitör (#28)

**Files:**
- Create: `app/lib/ui/app_shell.dart`, `app/lib/ui/office/office_screen.dart`, `app/lib/ui/monitor/monitor_screen.dart`, `app/lib/app_scope.dart`.
- Modify: `app/lib/main.dart`, `app/lib/l10n/app_tr.arb`, `app_en.arb`.
- Test: `app/test/ui/app_shell_test.dart`.

**Interfaces:**
- Consumes: `MarketRepository`, `ServerClock`, `Ticker` (Görev 3–5).
- Produces:
  - `AppScope` (`InheritedWidget`): `MarketController` sağlar.
  - `MarketController` (`ChangeNotifier`) alanları: `snapshot`, `playback`, `status` (`loading` / `live` / `stale` / `empty`), `lastRefresh`.
  - `MarketController` şunları yapar: açılışta `loadCached()` sonra `refresh()`; uygulama öne gelince (`AppLifecycleState.resumed`) ve her 30 dakikada bir `refresh()`.
- `main()` gerçek bağımlılıkları kurar (`path_provider` destek klasörü, `http.Client`, config'ten anahtar ve adres). Testler `StockGameApp(controller: ...)` ile sahte denetleyici verir.

- [ ] Başarısız widget testleri:
  - Açılışta ofis görünür; alt sekmeler Ofis, Eğitim, Profil.
  - Monitör alanına dokununca Piyasa/Haber/Portföy sekmeli monitör açılır; "← Ofis" ofise döner; Android geri tuşu da döner.
  - Monitör geçişi süresi `Duration(milliseconds: ≤ 250)` olarak tanımlı (sabit testte okunur; ölçüm Görev 12'de).
  - Ekran metinleri ARB'den gelir: `tr` ve `en` yerel ayarında sekme adları ilgili dilde.
- [ ] Uygula. Ofis görseli ve belirteçler Görev 6'dan, düzen Figma çerçevelerine göre.
- [ ] l10n denetimi: `flutter gen-l10n`, sonra `git add -N lib/l10n && git diff --exit-code`. Testler yeşil.
- [ ] Commit: `feat(app): add office, bottom tabs and monitor shell (Refs #28)`.

### Task 8: Piyasa listesi ve monitör sekmeleri (#28)

**Files:** Create `app/lib/ui/monitor/market_list.dart`, `news_placeholder.dart`, `portfolio_placeholder.dart`, `app/lib/ui/widgets/change_label.dart`, `sparkline.dart`. Test: `app/test/ui/market_list_test.dart`.

- [ ] Başarısız widget testleri (fikstür anlık görüntüsü + sahte saat):
  - Liste 20 şirketi `universe.json` sırasıyla gösterir; her satırda ad, `formatKurus` fiyatı, ▲/▼ ve yüzde değişim.
  - Sahte saat 10 sn ilerletilince değişen fiyat ekranda güncellenir.
  - Değişim negatifse ▼ simgesi ve "düşüş" semantik etiketi, pozitifse ▲ ve "yükseliş", sıfırsa simge yok.
  - Başlıkta başlangıç nakdi `GameConfig.startingCash` ile gösterilir (Faz 5'e kadar sabit).
  - Haber ve Portföy sekmeleri yer tutucu metni gösterir (ARB).
  - Satıra dokunmak hisse ekranına gider (rota adı testte doğrulanır).
- [ ] Uygula.
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): add live market list and monitor tabs (Closes #28)`.

### Task 9: Çevrimdışı ve bayat veri durumu (#30)

**Files:** Create `app/lib/ui/widgets/stale_banner.dart`, `empty_state.dart`. Modify `MarketController`. Test: `app/test/ui/offline_test.dart`.

- [ ] Başarısız testler:
  - Önbellek var + `refresh()` `failed` → piyasa önbellekle açılır; pencere "şimdi"yi kapsıyorsa bant yok.
  - Önbellek var + saat son pencerenin sonunu geçmiş → "Veri güncel değil" bandı ve son fiyat; uygulama çökmez.
  - Önbellek yok + `refresh()` `failed` → boş durum ekranı ve "Tekrar dene" düğmesi; düğme `refresh()` çağırır.
  - Bozuk önbellek dosyası (elle bozulmuş JSON) → `loadCached()` `null` döner, uygulama boş duruma düşer ve sonraki `refresh()` ile düzelir.
  - Yeniden bağlanınca (`refresh()` `updated`) bant kalkar.
- [ ] Uygula.
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): continue offline with stale-data banner (Closes #30)`.

### Task 10: Hisse ekranı ve grafik (#29)

**Files:** Create `app/lib/ui/stock/stock_screen.dart`, `app/lib/ui/stock/price_chart.dart` (`CustomPainter`). Test: `app/test/ui/stock_screen_test.dart`, `app/test/ui/price_chart_test.dart`.

- [ ] Başarısız testler:
  - Hisse ekranı şunları gösterir: şirket adı, güncel fiyat, değişim (▲▼ + yüzde), 1G/1H/1A/Tümü seçici (varsayılan 1G), AL ve SAT düğmeleri.
  - AL ve SAT pasiftir (`onPressed == null`) ve semantik etiketleri vardır.
  - Sağ üstte Haber düğmesi vardır; dokununca "yakında" alt sayfası açılır (Faz 6 bağlar).
  - Dönem değişince grafiğe `ChartSeries.build` ile o dönemin serisi verilir (sahte seri sağlayıcıyla doğrulanır).
  - Grafik kapanış çizgisi olarak çizilir. Boş seri ya da tek nokta çökmez. Tüm değerler eşitken bölme hatası olmaz.
  - 10 sn ilerleyince fiyat ve grafiğin son noktası güncellenir.
- [ ] Uygula.
- [ ] Testler yeşil.
- [ ] Commit: `feat(app): add stock screen with price chart and passive buy/sell (Closes #29)`.

### Task 11: Profil, sürüm ve erişilebilirlik (#57, #52)

**Files:**
- Create: `app/lib/ui/profile/profile_screen.dart`, `app/lib/ui/education/education_placeholder.dart`.
- Modify: `app/pubspec.yaml` (`version: 0.2.0+2`).
- Test: `app/test/ui/profile_test.dart`, `app/test/ui/accessibility_test.dart`. Belge: `docs/erisilebilirlik-kontrol.md` (TalkBack elle kontrol listesi).

- [ ] Başarısız testler:
  - Profil `0.2.0 (2)` sürüm metnini gösterir (`PackageInfo.setMockInitialValues`).
  - `User-Agent` sürümü aynı kaynaktan okunur.
  - Erişilebilirlik: her ekran (ofis, monitör 3 sekme, hisse, Eğitim, Profil, boş durum, bayat bant) 360×640 dp'de `textScaler: TextScaler.linear(2.0)` ile çizilir; `tester.takeException()` `null` olur (taşma yok).
  - Dokunulabilir her öğe ≥ 48×48 dp (`androidTapTargetGuideline`).
  - Etiketli öğeler `labeledTapTargetGuideline`'a uyar.
  - Metin kontrastı `textContrastGuideline`'a uyar.
- [ ] Uygula.
- [ ] Testler yeşil. Elle kontrol listesi yazılır (cihazda Görev 12'de doldurulur).
- [ ] Commit: `feat(app): show app version and pass accessibility checks (Closes #57)`.

### Task 12: Ölçümler, çökme raporu kararı ve cihaz denemesi (#52, #53)

**Files:**
- Create: `app/integration_test/monitor_transition_test.dart`, `docs/adr/0010-crash-reporting.md`.
- Modify: `docs/gereksinimler.md` (ölçüm sonuçları).

**Ölçüm yöntemleri (NFR kapısı):**

| NFR | Yöntem | Geçme |
| --- | --- | --- |
| NFR-01 monitöre geçiş | `integration_test` profil modunda, referans cihazda: monitöre 10 kez dokun, `Stopwatch` dokunuştan Piyasa listesinin ilk tam karesine kadar (`WidgetsBinding.instance.endOfFrame`) | 10 ölçümün en kötüsü ≤ 500 ms |
| NFR-02 soğuk başlangıç | Sürüm derlemesi, `adb shell am start -W -S io.github.erenbag.stockgame/.MainActivity`; ofis etkileşime hazır olunca `reportFullyDrawn`; 5 çalıştırmada `TotalTime` ve `Fully drawn` | 5 ölçümün ortancası ≤ 3000 ms |
| NFR-04 ilk indirme | Temiz kurulum, canlı site: `MarketRepository.bytesDownloaded` ilk `refresh()` sonrası (debug günlüğüne tek satır, kişisel veri yok) | ≤ 2 MB (Faz 3'te site 815 KiB ölçüldü) |
| NFR-09 erişilebilirlik | Görev 11 otomatik testleri + `docs/erisilebilirlik-kontrol.md` TalkBack listesi cihazda | Liste tam |

- Referans cihaz: kullanıcının Android telefonu (model ve Android sürümü ölçüm kaydına yazılır). Ek olarak Pixel 7 emülatörü (API 37).
- [ ] Çökme raporu ADR-0010: karar kullanıcıdan alınır (aşağıdaki Açık kararlar 1), ADR yazılır.
- [ ] Ölçümler yapılır, sonuçlar `gereksinimler.md`'ye yazılır; tutmayan ölçüm olursa ilgili ekran düzeltilir ve yeniden ölçülür.
- [ ] Cihazda elle deneme:
  - canlı siteyle açılış, 10 sn'de fiyat değişimi;
  - uçak modunda açılış;
  - yatayda dikey kalma;
  - TalkBack listesi.
  Sonuç kaydedilir.
- [ ] Commit: `docs: record phase 4 measurements and crash reporting decision (Closes #52, Closes #53)`.

### Task 13: Faz kapanışı

**Files:** Modify `CHANGELOG.md` (`[app-v0.2.0]`), `docs/guvenlik.md` (MASVS Faz 4 kutuları; STRIDE "Yayın dosyaları" satırı: uygulama doğrular), `docs/mimari.md` (uygulama katmanları), `docs/plan.md` (4.x işaretleri), `docs/gereksinimler.md` (izlenebilirlik: FR-01/03/16/17 test adları), `CLAUDE.md` (Durum).

- [ ] Belgeler güncellenir; CHANGELOG bağlantıları `engine-v0.3.0` ve `app-v0.2.0` için düzeltilir. #48 kapanır (`Closes #48`: imza Faz 3'te, uygulama doğrulaması bu fazda).
- [ ] Tam doğrulama:
  - motor testleri + kapsama;
  - ruff;
  - `sync_config --check`;
  - `flutter analyze`, `flutter test`, l10n denetimi;
  - `flutter build apk --release`.
  Çıktılar rapora girer.
- [ ] Commit: `docs: close phase 4 docs and bump app to 0.2.0`.

---

## Açık kararlar (plan onayında sorulur)

1. **Çökme raporu (#53):** Öneri: yalnızca Play Console Android vitals. SDK yok, kişisel veri yok, gizlilik politikası basit kalır. Seçenek: kişisel veri toplamayan bir SDK; ek bağımlılık ve gizlilik metni gerektirir.
2. **Referans cihaz (NFR-02, NFR-01):** "orta segment" tanımı yok. Öneri: sizin telefonunuz referans olsun, model ve Android sürümü kayda geçsin.
3. **Grafik türü:** Öneri: Faz 4'te kapanış çizgisi; mum grafiği 2. seviye "Mum grafikleri" dersiyle birlikte Faz 6'da açılır (seviye kilidi). Seçenek: şimdiden mum grafiği.
4. **Değişim yüzdesinin referansı:** Karar verildi (2026-12-17): günlük kapanış herkes için Türkiye saatiyle 00:00 (21:00 UTC); değişim bir önceki günün kapanışına göre (`changeTodayBp`). Motor tarafı Görev 0.
5. **Haber düğmesi:** Öneri: Faz 4'te düğme görünür, "yakında" alt sayfası açar; haber metinleri ARB şablonlarıyla Faz 6'da gelir.
6. **Alan denetimi (görünen borsa kavramları):** fon NAV'ı Türkiye 00:00 (uyumlu); haftalık bilanço hafta içi Türkiye 09:00 ve temettü hak kullanımı açıklamadan 2 gün sonra 09:00 (gerçeğe yakın, değişmiyor); bilanço hafta sayacı Pazartesi 00:00 UTC (ekranda görünmüyor, değişmiyor). Oyunda tavan/taban (BIST günlük ±%10) yok: Faz 6 ders planında "Unutma: gerçek hayatta" notu olarak sorulacak.
