# Mimari

Bu doküman "parçalar neler ve veri nerede duruyor" sorusuna cevap verir. Her kararın gerekçesi `docs/adr/` altındadır; veri tabloları `docs/veri-modeli.md`, tehditler `docs/guvenlik.md` içindedir.

## Bağlam
Oyuncu yalnızca uygulamayla konuşur. Fiyatı motor üretir, telefon üretmez.

```mermaid
flowchart LR
    O([Oyuncu]) --> U[Flutter uygulaması]
    M[Fiyat motoru + zamanlanmış Actions] -->|statik dosyalar| P[(GitHub Pages)]
    P -->|fiyat, haber, bilanço| U
    U -.->|Faz 7: hesap ve yedek| S[(Supabase)]
```

## Kaplar
```mermaid
flowchart LR
    subgraph Actions[GitHub Actions, 6 saatte bir]
        E[Python motoru] --> ST[(Şifreli durum, repoda)]
        ST --> E
    end
    E -->|6 saatlik pencereler + manifest| P[(GitHub Pages)]
    subgraph Tel[Telefon]
        I[İndirme ve doğrulama] --> C[(Dosya önbelleği)]
        C -->|saate göre kırpılmış fiyat| UI[Ekranlar]
        C -->|fiyat ve olaylar| A[AccountController]
        UI -->|emir| A
        A <--> D[(Defter: SQLite, drift)]
        A -->|AccountState| UI
    end
    P --> I
    D -.->|Faz 7: yedek, RLS ile| S[(Supabase: Auth + Postgres)]
```
Akış: motor durumu okur, ilerler, pencereleri yazar (ADR-0001, 0003, 0004); Pages dosyaları sunar (0002); uygulama indirir, saate göre kırpar (0006), işlemleri atomik olarak yerel veritabanına yazar (0007); hesap bağlanınca yedek Supabase'e gider (0008). Çökme görünürlüğü yalnızca Play Console vitals ile sağlanır, uygulamada üçüncü taraf SDK yoktur (0010).

## Veri nerede, kime güvenilir

| Veri | Yer | Kim yazar | Kim okuyabilir | Güven |
| --- | --- | --- | --- | --- |
| Fiyat, haber, bilanço (pencere dosyaları) | Pages (herkese açık) | Motor | Herkes | Okuyan her şeyi görür; gizli iç değer yok, uygulama manifestin `schema_version` alanını ve JSON biçimini doğrular; manifest Ed25519 ile imzalı (ham bayt üzerinde `manifest.sig`) ve dosyalar SHA-256 ile bağlı; `fetch`/`verify`/`check` doğrular, uygulama da aynı doğrulamayı yapar (Faz 4, [#48](https://github.com/erenbag/stock-market-game/issues/48)) |
| Motor durumu (iç değerler, sayaçlar) | Repo, AES-GCM şifreli | Yalnızca Actions | Anahtarı olan | Anahtar `STATE_KEY` yalnızca Secrets'ta |
| Tohum, `STATE_KEY` | GitHub Secrets | Geliştirici | Yalnızca iş akışı | Repoya ve günlüğe girmez |
| Portföy, bakiye, emirler | Telefon SQLite | Uygulama | Cihaz sahibi | Cihaz kullanıcıya aittir; hile tek oyunculu oyunda kabul (liglerden önce) |
| Hesap, ilerleme yedeği | Supabase (Faz 7) | Giriş yapmış kullanıcı | Yalnızca kendi satırı (RLS) | Sunucu tarafında yetkilendirme; `service_role` anahtarı istemciye girmez |

**Güven sınırları:** (1) Pages/internet: içerik herkese açık kabul edilir, gizli bir şey konmaz. (2) Telefon: kullanıcı tarafından değiştirilebilir; oyunun adaleti buna dayanmaz, sıralama gelince bu sınır yeniden ele alınır. (3) Supabase: istemci doğrudan yazar, bu yüzden her tabloda RLS ve test zorunludur. (4) Actions: anahtar yalnızca burada bulunur.

## Uygulama katmanları (Faz 4-6)

`app/lib/` üç katmandan (`data`, `domain`, `ui`) ve bunları bağlayan iki denetleyiciden oluşur; fiyat hesabı yoktur, uygulama yalnızca imzalı dosyaları okur ve gösterir. Yalnızca "şimdi"ye kadar kısmi mum kurmak serbesttir (ADR-0006).

| Katman | Dosyalar | Görevi |
| --- | --- | --- |
| `lib/data` | `schema.dart`, `site_verifier.dart`, `server_clock.dart`, `market_repository.dart`, `market_source.dart`, `market_snapshot.dart`, `lesson_loader.dart` | Şema v1 ayrıştırma ve sınırlar; Ed25519 imza, SHA-256 özet ve yol izin listesi doğrulaması; HTTP `Date` başlığından sunucu saati farkı; yalnızca HTTPS, yönlendirmesiz indirme ve doğrulanmadan önbelleğe girmeyen atomik disk önbelleği (okuma, doğrulama ve ayrıştırma ayrı isolate'ta; manifest ve imza bu süreçte yüklenmiş kopyayla bayt bayt aynıysa dosyalar yeniden okunmaz, yalnız saat düzeltilir); denetleyiciye bakan arayüz; ders metnini uygulama paketinden okuyup sıkı denetleme, dilde dosya yoksa Türkçesi (Faz 6) |
| `lib/data/ledger` | `ledger.drift`, `ledger_database.dart`, `ledger_store.dart`, `ledger_rows.dart`, `progress_store.dart`, `ledger_catch_up.dart`, `ledger_backup.dart`, `ledger_steps.dart` (üretilir), `audit.dart`, `ledger_copy_audit.dart` | Defter (Faz 5): tablolar ve tetikleyiciler, açılış ve şema sürümü; emirler ve piyasa olayları tek transaction'da; göçler ve göç öncesi yedek; seviye, ders ve görüldü işaretleri (Faz 6); A-1…A-14 denetimleri ([`veri-modeli.md`](veri-modeli.md)) |
| `lib/domain` (piyasa) | `market_playback.dart`, `chart_series.dart`, `money.dart`, `ticker.dart`, `time_format.dart` | "Şimdi"ye göre tick fiyatı, günlük değişim (21:00 UTC gün sınırı) ve grafik serisi; kuruş biçimi; 10 sn'lik tick yayını; saat biçimi |
| `lib/domain` (hesap) | `account.dart`, `trade_math.dart`, `market_events.dart`, `catch_up_result.dart`, `trade_preview.dart`, `fund_order_preview.dart`, `portfolio_view.dart`, `movement.dart` | Hesap modeli ve ret kodları; tamsayı para hesabı; sıradaki temettü, fon emri ya da zarar kes; pencere önizlemeleri; portföy değeri ve dağılımı (Faz 5) |
| `lib/domain` (haber ve eğitim, Faz 6) | `news_feed.dart`, `day_closes.dart`, `level_condition.dart`, `level_rules.dart`, `lesson.dart`, `indicators.dart`, `valuation.dart`, `turkish_order.dart` | Haber, bilanço ve temettüden "şimdi"ye kadarki akış; gün kapanışlarının işlemlerden yeniden kurulması; seviye şartları ve araçların seviyesi (`requiredLevel`); ders kataloğu; ortalama ve RSI; F/K ve PD/DD. Kod döndürür, metin değil |
| `lib/config` | `game_config.g.dart`, `level_rules.g.dart` | `config/game.json` ve `config/levels.json`'dan üretilir (`scripts/sync_config.py`) |
| `lib/market_controller.dart` | | `ChangeNotifier`: kaynağı yükler, öndeyken 30 dakikada bir ve uygulama her öne geldiğinde yeniler (arka planda zamanlayıcı durur), bayat/boş durumu bildirir |
| `lib/account_controller.dart` | | `ChangeNotifier`: ilk kareden ve ilk yenileme denemesinden sonra defteri (`lib/data/ledger`) açar, her tick'te piyasa olaylarını uygular, emirleri tek sırada çalıştırır, seviyeyi aynı sırada değerlendirir (Faz 6); işlemin neden kapalı olduğunu kod olarak verir (Faz 5) |
| `lib/ui` | `app_shell`, `office`, `monitor`, `news`, `stock`, `fund`, `trade`, `level`, `profile`, `education`, `theme` (+ `widgets`) | Alt sekmeler, ofis, monitör (Piyasa/Haber/Portföy, değer tablosu), haber listesi, hisse ve fon ekranı, çizgi ve mum grafiği, göstergeler, emir pencereleri (AL/SAT, zarar kes, fon), seviye pencereleri ve kilitler, dersler ve pop-up'lar, profil, tema; ekran metni ARB'den |

### İşlem akışı (Faz 5)

1. `MarketController` veriyi yerleştirir; `AccountController` ilk kareden sonra defteri açar. Sunucu saati hiç görülmediyse ya da uygulama öne geldikten sonra yenileme bitmediyse deftere dokunmaz.
2. Yeni veride, her tick'te ve her emirden önce, son işlenen andan (`market_cursor`) şimdiki tick'e kadarki temettü, fon emri ve zarar kesler zaman sırasıyla tek transaction'da uygulanır.
3. Emir penceresi açılırken bir emir kimliği üretir; onay `AccountController` sırasından `LedgerStore`'a gider. Fiyat o anki tick'ten okunur; aynı kimlik ikinci kez uygulanmaz. Fon emri bir sonraki günlük fiyatı bekler (0011).
4. Ekranlar değişmez `AccountState`'i ve işlemin neden kapalı olduğunu (`TradeBlock`) okur; metin ARB'den gelir.

### Haber ve seviye akışı (Faz 6)

1. Haber listesi her tick'te bir kez hesaplanır; liste ve okunmamış noktası aynı sonucu kullanır. Uygulama öne gelince ilk yenileme bitene kadar haber saati durur; soğuk açılışta da ilk yenileme bitene kadar verinin üretildiği anı geçmez (`MarketController.checkedNowMs`; değer tablosundaki bilançolar da bu saate bakar). Sunucuya ulaşılmadan hiçbir haber "görüldü" sayılmaz (`clockChecked`).
2. Seviye; defter açılınca, piyasa günü kapanınca, yeni veri inince ve ders bitince değerlendirilir ([`veri-modeli.md`](veri-modeli.md) §6). Şartlar üretilen `levelRules`'tan gelir.
3. Kilitler ekranda gösterilir, ama yeni zarar kesi ve sektör fonu alımını reddeden defterdir (`levelLocked`). Mum, gösterge ve değer tablosu yalnız ekranda kilitlidir; fiyatı etkilemezler.
4. Ders pop-up'ı (`LessonOffers`) ve seviye penceresi (`LevelUpWindow`) uygulamanın gezginini izler; açık pencerenin üstüne çıkmaz, onun kapanmasını bekler.

Durum yönetimi ek paket olmadan `ChangeNotifier` + `ListenableBuilder` ile, grafik `CustomPainter` ile yapılır. "Şimdi" her yerde `ServerClock.nowMs()`'tir; `DateTime.now()` yalnızca orada geçer.

## Kararlar (ADR)

0001 statik dosya ve zamanlanmış motor; 0002 GitHub Pages; 0003 repoda şifreli durum; 0004 sayaç tabanlı RNG; 0005 kuruş tamsayı; 0006 gelecek veri dosyada, istemci kırpar; 0007 cihazda SQLite (drift); 0008 Supabase (Firebase yerine); 0009 Kanban, TDD, kısa dallar; [0010](adr/0010-crash-reporting.md) çökme raporu yalnızca Play Console vitals (Kabul edildi, 2026-12-18); [0011](adr/0011-forward-priced-fund-orders.md) fon emri bir sonraki günlük fiyattan (2026-12-23); [0012](adr/0012-news-effect-at-once.md) haberin etkisi haber anında, model geçiş anıyla değişir (Kabul edildi, 2026-12-23); [0013](adr/0013-guest-without-server-identity.md) misafirin sunucuda kimliği yok, bulut kopyası SQLite dosyası (Kabul edildi, 2026-12-25). Ayrıntı: `docs/adr/`.
