# İlk Sürüm Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tasarım dokümanındaki "İlk sürüm" satırlarını 7 fazda, her faz sonunda denenebilir bir çıktıyla teslim etmek.

**Architecture:** Python motoru (`engine/`) tohumlu ve deterministik olarak fiyat, haber, fon ve temettü üretir ve bunları statik dosyalara yazar. Zamanlanmış GitHub Actions motoru 6 saatte bir çalıştırıp sonraki ~12 saatin dosyalarını (6 saatlik pencereler hâlinde) ücretsiz statik barındırmaya yükler. Flutter uygulaması (`app/`) dosyaları indirir, saate göre oynatır; al-sat ve portföy telefonda tutulur, hiçbir fiyat telefonda hesaplanmaz.

**Tech Stack:** Python 3.12, pytest, ruff, cryptography (durum şifreleme); Flutter (stable) + Dart, flutter_test; GitHub Actions; GitHub Pages; Faz 7'de Supabase (Auth + Postgres + RLS).

**Spec:** `docs/tasarim.md`

**Ayrıntı düzeyi:** Faz 1 adım adım yazıldı. Faz 2-7 görev, arayüz, bitiş ölçütü ve test yaklaşımı düzeyindedir; her faza başlamadan önce o faz için adım adım plan `docs/superpowers/plans/YYYY-MM-DD-faz-N-<ad>.md` olarak yazılır ve onaya sunulur (CLAUDE.md kuralı). Bunun nedeni Faz 2+ ayrıntılarının aşağıdaki açık sorulara bağlı olması.

## Global Constraints

- Gerçek şirket adı, gerçek borsa verisi, gerçek para, yatırım tavsiyesi, şans kutusu yok.
- Fiyat hesabı yalnızca motorda; uygulama hazır dosyayı okur.
- Motor tohumlu ve deterministik: aynı tohum + aynı başlangıç zamanı = bayt bayt aynı çıktı.
- Tohum ve anahtarlar yalnızca GitHub Secrets'ta (`MARKET_SEED`, `STATE_KEY`); yerelde `.env` (gitignore'da).
- Açık kararlar `config/game.json`'da: `game_name: "borsa-oyunu"`, `starting_cash: 100000`, `commission_rate: 0.001`, `tick_seconds: 10`, `window_hours: 12`, `signal_accuracy: 0.7`.
- Oyun adı yalnızca `config/game.json`'da; uygulama etiketi ve ekran yazıları oradan üretilir.
- Dikey ekran; monitöre geçiş ≤ 0,5 sn.
- 20 şirket, 5 sektör; şirketler batmaz (fiyat tabanı var).
- Sinyaller 10'da 7 tutar (`signal_accuracy`); yeni haber modelinde bu, söylentilerin doğrulanma oranıdır ([ADR-0012](adr/0012-news-effect-at-once.md)).
- Bütün zamanlar UTC epoch milisaniye; ekranda yerel saat.
- Kod/yorum/commit İngilizce; ekran metinleri Türkçe.
- İki dile hazır (i18n): ilk sürüm Türkçe çıkar, İngilizce sonra eklenir. Ekran metni koda gömülmez (Flutter ARB, `app/lib/l10n/app_tr.arb`); motor görünen metin üretmez, yalnızca şablon kimliği + değerler yazar; dersler dil başına ayrı dosyada. Şirket ve fon adları dilden bağımsız özel addır.
- Önce Android. Paket kimliği: `io.github.erenbag.stockgame` (oyun adından bağımsız, mağazaya çıktıktan sonra değişmez).
- Play Console hedef yaş: 13+ (içerik herkese uygun; 13 altı için Aileler programına girilmez).
- Tek geliştirici: motor ve uygulamayı aynı kişi yazar; fazlar sıralı.

## Review Focus

1. **Telefon saati yanlış / elle değiştirilmiş:** uygulama fiyatı cihaz saatine göre değil, indirmenin HTTP `Date` başlığından hesaplanan sunucu saati farkıyla seçer. Test: Faz 4 `ServerClock` testi (saat 2 saat ileri iken doğru tick).
2. **Uygulama uzun süre kapalı / veri penceresi bitti:** son dosya geçmişteyse uygulama son fiyatta durur, "veri güncel değil" gösterir, çökmez; zarar kes ve temettü açılışta geriye dönük uygulanır. Test: Faz 4 ve Faz 5.
3. **Actions gecikir ya da bir çalışma başarısız olur:** 6 saatte bir 12 saat üretildiği için en az 6 saat tampon var; motor bir önceki pencereyle çakışan kısmı aynı üretir (deterministik). Test: Faz 3 "iki ardışık çalışmanın çakışan tickleri eşit".
4. **Fiyat sıfıra/negatife düşmesi, aşırı uçuş:** fiyat tabanı ve log-fiyat ortalamaya dönüşü. Test: Faz 2, 50 tohum × 1 yıl özellik testi.
5. **Komisyon ve yuvarlama:** küçük alımlarda komisyon, kuruş yuvarlaması, eldekinden fazla satış, nakitten fazla alım. Test: Faz 5 `trade_math_test.dart` ve `stock_trade_test.dart` sınır testleri.

---

## Faz kapıları

Ortak tanım; her fazın kendine özgü kısmı fazın başındaki "Kapı" satırındadır.

- **Giriş kapısı:** o fazın ayrıntılı planı `docs/superpowers/plans/` altında yazılmış ve onaylanmış (`CLAUDE.md`); fazın issue'ları Hazır tanımını sağlıyor ([`surec.md`](surec.md)); önceki fazın çıkış kapısı geçilmiş.
- **Çıkış kapısı:** işler Bitti tanımını sağlıyor (`surec.md`); faz sonunda denenebilir çıktı gösterilebiliyor; kod incelemesi ve doğrulama çıktısı var; `CHANGELOG.md` güncel ve sürüm etiketi atılmış; backlog birlikte gözden geçirilmiş; ilgili [güvenlik](guvenlik.md) maddeleri işaretli; faza özgü ek şart varsa "Kapı" satırında yazılı.

Gereksinim numaraları [`gereksinimler.md`](gereksinimler.md), güvenlik maddeleri [`guvenlik.md`](guvenlik.md), veri tabloları [`veri-modeli.md`](veri-modeli.md) (cihaz veritabanı 2026-12-23'te kesinleşti; Supabase bölümü Faz 7'ye kadar taslak), test katmanları [`test-stratejisi.md`](test-stratejisi.md) içindedir.

---

## Dosya yapısı (hedef)

```
config/game.json                 # single source of open decisions + game name
engine/
  pyproject.toml
  market_engine/
    __init__.py
    config.py                    # load config/game.json
    rng.py                       # counter-based, keyed random streams
    universe.py                  # companies, sectors, funds (static definitions)
    model.py                     # fundamental value + price dynamics (pure functions)
    news.py                      # news templates and event generation
    news_v2.py                   # new news model, its versions and switch times (ADR-0012)
    funds.py                     # sector funds + independent funds (daily NAV)
    dividends.py                 # weekly earnings + dividend events
    impact.py                    # PriceImpact interface (v1: NoImpact)
    simulator.py                 # steps the market over a time range
    state.py                     # save/load (+ encrypt) engine state
    history.py                   # pre-launch history + candle aggregation
    publish.py                   # write output files (schema v1)
    cli.py                       # `python -m market_engine ...`
  tests/
app/                             # flutter create output
  lib/
    config/  data/  domain/  ui/
  test/
scripts/sync_config.py           # config/game.json -> app assets + Android label
.github/workflows/ci.yml         # tests on every push/PR
.github/workflows/publish.yml    # scheduled engine run + upload
docs/
```

## Çıktı dosyaları (şema v1, Faz 2'de kurulduğu hâliyle)

Barındırma kökünde. Bütün zamanlar UTC epoch milisaniye (`*_ms`), fiyatlar kuruş tamsayı, NAV'lar 10⁴ ile çarpılmış tamsayı (`nav_e4`).

| Dosya | İçerik | Güncellenme |
| --- | --- | --- |
| `manifest.json` | `schema_version` (1), `generated_at_ms`, `tick_seconds`, `windows`: `[{start_ms, end_ms, path}]` (başlangıca göre sıralı; bitişi son 2 günde olan pencereler), `files`: `{yol: sha256 hex}` (Faz 3) | her çalışma |
| `manifest.sig` | `manifest.json`'un tam baytları üzerinde base64 Ed25519 imzası; açık anahtar `config/game.json` > `data_public_key` (Faz 3) | her çalışma |
| `universe.json` | `sectors`, `companies` (`id`, `name`, `sector_id`, `shares_outstanding`, `dividend_yield`), `funds` (`id`, `name`, `kind`, `sector_id`, `risk`) | nadiren |
| `ticks/<start_ms>.json.gz` | 6 saatlik pencere (00/06/12/18 UTC), 10 sn adım: `{start_ms, step_ms, companies: [id], prices: {id: [2160 kuruş]}}`. İndeks anlamı: `prices[id][i]` = `start_ms + i·step_ms` anındaki fiyat; pencerenin bitiş anındaki fiyat bir sonraki pencerenin 0. indeksidir | her çalışma |
| `candles/1m.json.gz` | son 24 saat, 1 dk mumlar: `{id: [[t_ms, o, h, l, c]]}` | her çalışma |
| `candles/1h.json.gz` | son 31 gün, 1 sa mumlar (aynı biçim) | her çalışma |
| `candles/1d.json.gz` | açılıştan önceki geçmiş + sonrası, günlük mumlar (aynı biçim) | her çalışma |
| `news.json` | son 30 gün + yayınlanan pencerelerdeki ileri tarihli haberler: `[{id, time_ms, kind, template_id, company_id, sector_id, params}]` (etki değeri yok). `kind`: `fundamental`, `rumor`, `sector`; yeni modelde ayrıca `major`, `long_term`, `rumor_confirmed`, `rumor_denied`. Son ikisinde isteğe bağlı `follow_up_of` (söylentinin `id`'si) bulunur | her çalışma |
| `corporate.json` | `{earnings: [{company_id, time_ms, week_index, net_income_kurus, eps_kurus, book_value_per_share_kurus}], dividends: [{company_id, announce_ms, ex_ms, amount_per_share_kurus}]}`; bilançolar son 30 gün, temettüler son 400 gün tutulur (`announce_ms`'e göre; uzun süre açılmayan uygulama temettü kaçırmasın); tutarı 0 kuruşa yuvarlanan temettü üretilmez | her çalışma |
| `funds.json` | `{fund_id: [[day_ms, nav_e4]]}` (`day_ms` = o günün 21:00 UTC NAV anı) | her çalışma |

Mum kovaları UTC'ye hizalıdır (`t_ms` kovanın başlangıcı); günlük mum istisnadır: piyasa gününe hizalanır ve 21:00 UTC'de (Türkiye 00:00) başlar (`config/game.json` > `market_day_start_utc_hour`). Fon NAV anı da aynı sınırdır.

**Uygulama için sözleşme (gelecek veri dosyada durur):** dosyalar "şimdi"den 12-18 saat ilerisini içerir. `news.json`, `corporate.json` ve `funds.json` yayınlanan pencerelerin içindeki ileri tarihli kayıtları da taşır; mum dosyaları da pencerelerin sonuna kadar üretilmiş mumları içerir. Bu yüzden uygulama:

- her şeyi (tick, mum, haber, bilanço, temettü, fon fiyatı) sunucu saatiyle düzeltilmiş cihaz saatine göre kırpar; `time_ms` / `announce_ms` / `day_ms` / mum `t_ms` "şimdi"den sonra olan kayıt gösterilmez,
- "şimdi"yi içeren (ona taşan) mum kovasını dosyadan almaz; o kovayı tick'lerden, kovanın başından "şimdi"ye kadar yeniden kurar (aksi hâlde mumun `h`/`l`/`c` değeri geleceği gösterir).

**Faz 3 için notlar:**

- `genesis` ve `advance` aynı Linux runner türünde çalıştırılır (işletim sistemleri arası kayan nokta belirlenimi doğrulanmadı).
- Motor `pip install -e engine` ile kurulur (haber şablonları paket verisi olarak okunur).
- Durum dosyası yayınlanan klasörün (`--out`) dışında tutulur; CLI içerideyse reddeder.
- `advance`, `--out` durum dosyasının gerisindeyse (son yayın gitmemiş, durum kaydedilmiş) çıkış kodu 3 ile durur; yayın önce geri yüklenmelidir. `--out`'un önde olması sorun değildir.
- Durum dosyası tohumun parmak izini taşır; farklı `MARKET_SEED` ile `advance` çıkış kodu 3 verir.
- `config/game.json`'daki `tick_seconds`, `window_hours`, `signal_accuracy` ve `market_day_start_utc_hour` piyasa yaşarken değiştirilmez (değişiklik yeni `genesis` demektir). Yeni haber modeli oranı `NewsModel.accuracy`'den okur; bir test ikisini eşit tutar, değişiklik yeni model sürümü ve geçiş anı ister (`docs/runbook.md` 15).

---

## Faz 1: Kurulum

**Bitiş ölçütü:** `engine` testleri ve `app` testleri yerelde ve CI'da geçiyor; boş uygulama Android'de dikey açılıyor, başlığında `config/game.json`'daki ad görünüyor.
**Test yaklaşımı:** pytest duman testi + config yükleme testi; flutter widget duman testi; CI her push'ta ikisini çalıştırır.
**Önkoşul:** Flutter SDK + Android Studio kurulu, `flutter doctor` temiz.

### Task 1.1: Motor iskeleti ve config yükleme

**Files:**
- Create: `engine/pyproject.toml`, `engine/market_engine/__init__.py`, `engine/market_engine/config.py`
- Test: `engine/tests/test_config.py`

**Interfaces:**
- Produces: `market_engine.config.GameConfig` (frozen dataclass: `game_name: str`, `currency: str`, `starting_cash: int`, `commission_rate: float`, `tick_seconds: int`, `window_hours: int`, `signal_accuracy: float`); `load_config(path: Path | None = None) -> GameConfig` (varsayılan: repo kökündeki `config/game.json`; `_` ile başlayan anahtarları yok sayar).

- [ ] **Step 1: Failing test yaz**

```python
def test_load_config_reads_repo_defaults():
    cfg = load_config()
    assert cfg.game_name == "borsa-oyunu"
    assert cfg.starting_cash == 100000
    assert cfg.commission_rate == 0.001
    assert cfg.tick_seconds == 10

def test_load_config_rejects_missing_key(tmp_path):
    p = tmp_path / "game.json"; p.write_text('{"game_name": "x"}')
    with pytest.raises(ValueError, match="starting_cash"):
        load_config(p)
```

- [ ] **Step 2:** `cd engine && python -m pytest -v` → FAIL (`ModuleNotFoundError`)
- [ ] **Step 3:** `pyproject.toml` (setuptools, `requires-python = ">=3.12"`, dev extras: `pytest`, `ruff`), `config.py` yaz.
- [ ] **Step 4:** `python -m pytest -v` → 2 passed; `ruff check .` → temiz
- [ ] **Step 5:** Commit `chore(engine): scaffold package and config loader`

### Task 1.2: Flutter iskeleti, dikey kilit, çeviri altyapısı, adın config'ten gelmesi

**Files:**
- Create: `app/` (`flutter create --org io.github.erenbag --project-name stockgame --platforms android,ios app`), `scripts/sync_config.py`, `app/assets/config/game.json` (üretilir), `app/lib/config/game_config.dart`
- Modify: `app/lib/main.dart`, `app/pubspec.yaml`, `app/android/app/src/main/AndroidManifest.xml` (`android:label="@string/app_name"`), `app/android/app/src/main/res/values/strings.xml`
- Test: `app/test/smoke_test.dart`, `engine/tests/test_sync_config.py`

**Interfaces:**
- Also: `flutter_localizations` + `intl`, `l10n.yaml`, `app/lib/l10n/app_tr.arb` (şablon dil), `app_en.arb` (boş iskelet; eksik anahtar Türkçeye düşer). Test: `smoke_test` içinde `Localizations.localeOf` varsayılanı `tr`.
- Produces: `GameConfig.load() -> Future<GameConfig>` (Dart; asset'ten okur, alanlar Python ile aynı adlar camelCase); `scripts/sync_config.py` → `app/assets/config/game.json` kopyası ve `strings.xml` içinde `app_name`.

- [ ] **Step 1:** Failing testler: Python `test_sync_config_writes_label` (geçici klasörde `strings.xml`'de `<string name="app_name">borsa-oyunu</string>`); Dart `smoke_test`: uygulama açılınca `find.text('borsa-oyunu')` bulunur.
- [ ] **Step 2:** Çalıştır → FAIL
- [ ] **Step 3:** `flutter create`, `sync_config.py`, `main.dart`'ta `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` ve config'ten başlık.
- [ ] **Step 4:** `python -m pytest`, `cd app && flutter test`, `flutter analyze` → hepsi temiz; `flutter run` ile telefonda dikey açılış elle doğrulanır.
- [ ] **Step 5:** Commit `chore(app): scaffold flutter app with portrait lock and config-driven name`

### Task 1.3: CI ve komutlar

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `CLAUDE.md` (Komutlar bölümü), `README.md`

- [ ] **Step 1:** `ci.yml`: iki iş: `engine` (setup-python 3.12, `pip install -e engine[dev]`, `ruff check`, `pytest`), `app` (subosito/flutter-action stable, `python scripts/sync_config.py --check`, `flutter analyze`, `flutter test`). `--check`: üretilen dosyalar config'le uyuşmazsa çıkış kodu 1.
- [ ] **Step 2:** Push → Actions'ta iki iş yeşil.
- [ ] **Step 3:** Commit `ci: run engine and app tests on push`

---

## Faz 2: Fiyat motoru (Python)

**Bitiş ölçütü:** aynı tohum aynı piyasayı üretir (test); 1 yıllık geçmiş çıkar; şema v1 dosyaları yerel klasöre yazılır; durum kaydedilip kaldığı yerden devam edilir ve kesintisiz çalışmayla aynı sonucu verir.
**Test yaklaşımı:** saf fonksiyonlara birim testi; çok tohumlu özellik testleri (fiyat > taban, ortalamaya dönüş, sinyal isabeti 0,7 ± 0,05); altın dosya testi (sabit tohumun ilk 100 tick'i) kütüphane sürümüyle akış değişirse yakalar.

| Görev | İçerik | Arayüz (üretilen) | Testler |
| --- | --- | --- | --- |
| 2.1 RNG | Sayaç tabanlı, anahtarlı akışlar: her (tohum, akış adı, adım) bağımsız; şirket eklemek diğerlerini değiştirmez; durum dosyasına RNG durumu yazılmaz | `Stream(seed: bytes, name: str)`, `.normal(step: int) -> float`, `.uniform(step: int) -> float` | aynı girdi aynı sayı; farklı ad bağımsız; 10⁵ örnekte ortalama/varyans |
| 2.2 Evren | 20 kurgusal şirket, 5 sektör, başlangıç gerçek değeri, oynaklık, temettü politikası; 2 bağımsız fon + sektör fonları; risk 1-7 | `Company`, `Fund`, `build_universe() -> Universe` | 20 şirket, 5 sektör × 4; adlar benzersiz; yasak gerçek ad listesiyle çakışma yok |
| 2.3 Fiyat modeli | Gerçek değer: yavaş log-rastgele yürüyüş + temelli haber sıçraması (kalıcı). Fiyat: gerçek değere log-ortalamaya dönüş + gürültü + söylenti şoku (geçici, sönümlenir). Taban: başlangıç fiyatının %2'si. `dt`'ye duyarlı (10 sn ve 1 dk adımda aynı dağılım) | `step(state: CompanyState, dt: float, shocks: Shocks, draws: Draws) -> CompanyState` (saf) | taban; uzun vadede fiyat/değer oranı 1 çevresinde; kalıcı ve geçici şokun farkı |
| 2.4 Fiyat etkisi kancası | `PriceImpact` protokolü; v1'de `NoImpact` sıfır döner; simülatör her adımda çağırır | `PriceImpact.shock(company_id, t) -> float` | `NoImpact` ile sonuç kancasız sonuçla aynı |
| 2.5 Haberler | Şablonlar: olay türü (temelli/söylenti/abartı), etki gücü, süre, şirket/sektör; metin üretilmez, `template_id` + `params` yazılır (uygulama dile göre metni kurar); her şablonun TR metni `engine/market_engine/news_templates.json`'da referans ve test için durur ve Faz 4'te ARB'ye aktarılır; sinyal içeren haberlerde yön `signal_accuracy` olasılıkla doğru | `NewsEvent(id, time, company_id, kind, template_id, params: dict[str, str | int | float], strength, duration)`, `generate_news(...)` | 1000 sinyalde isabet 0,65-0,75; her `template_id`'nin TR metni var ve `params` yer tutucularıyla birebir eşleşiyor; temelli haber gerçek değeri kalıcı değiştirir, söylenti değiştirmez |
| 2.6 Bilanço ve temettü | Haftada bir bilanço (haber + gerçek değer etkisi); temettü olayları (hak kullanım zamanı, hisse başı TL) | `EarningsReport`, `DividendEvent(company_id, ex_time, amount_per_share)` | her şirket haftada tam 1 bilanço; temettü fiyatı tutar kadar düşürür |
| 2.7 Fonlar | Sektör fonu: bileşen hisselerden günlük NAV; para piyasası fonu (düşük oynak, yavaş artan), ikinci bağımsız fon (daha oynak); günde bir fiyat | `fund_navs(day) -> dict[str, int]` | sektör fonu bileşenleri izler; para piyasası günlük düşüş oranı çok düşük |
| 2.8 Simülatör + durum | Zaman aralığını adımlar; durum kaydet/yükle (JSON, isteğe bağlı şifreli); `run(a→c)` = `run(a→b)` + kaydet + yükle + `run(b→c)` | `Simulator.run(start_ms, end_ms, step_s) -> Iterator[Tick]`, `save_state(path, key?)`, `load_state(path, key?)` | bölünmüş çalışma = kesintisiz çalışma (bayt eşit) |
| 2.9 Geçmiş + mumlar | Açılıştan önce 1 yıl, 1 dk adımla; 1m/1h/1d mumlar | `generate_history(start_ms, days=365)`, `aggregate(ticks, interval) -> list[Candle]` | 365 günlük mum; OHLC tutarlı (low ≤ open,close ≤ high) |
| 2.10 Yayın dosyaları + CLI | Şema v1 dosyalarını yazar; `python -m market_engine genesis --out DIR`, `advance --state S --out DIR --until <ms>` | `write_outputs(dir, ...)` | dosyalar JSON şemasına uyar; aynı tohumla iki çalışma aynı dosyaları üretir |

---

## Faz 3: Yayın hattı

**Bitiş ölçütü:** dosyalar kendiliğinden yenileniyor: Actions 6 saatte bir çalışıyor, barındırmadaki `manifest.json` güncelleniyor, durum repoya şifreli yazılıyor.
**Test yaklaşımı:** CLI uçtan uca testi (geçici klasörde iki ardışık `advance`, çakışan ticklerin eşitliği); workflow `workflow_dispatch` ile elle tetiklenip çıktı URL'den indirilerek doğrulanır; durum dosyasının şifresiz açılamadığı test edilir.

- ✅ 3.1 `publish.yml`: `schedule: cron "17 */6 * * *"` + `workflow_dispatch`; secrets `MARKET_SEED`, `STATE_KEY`; motoru çalıştır; şifreli `state/engine.state.enc` dosyasını korumalı `main`'e değil, korumasız `engine-state` dalına commit'le (`[skip ci]`, 60 gün kuralını da karşılar); Pages içeriği ayrıca dağıtılır ([#22](https://github.com/erenbag/stock-market-game/issues/22)).
- ✅ 3.2 Barındırmaya yükleme (GitHub Pages, `actions/deploy-pages`); eski pencereleri 2 gün sonra sil.
- 3.3 İlk "genesis" çalıştırması (1 yıllık geçmiş) ayrı bir elle tetiklenen iş. ✅ Workflow hazır; ilk gerçek çalıştırma canlıya almada (birleştirme sonrası, açık).
- ✅ 3.4 İzleme: çalışma başarısızsa Actions e-postası; `manifest.generated_at_ms` 8 saatten eskiyse CI rozetinde kırmızı (basit kontrol işi).
- ✅ 3.5 Yayınlanan dosyaları imzala, uygulamada doğrula: motor tarafı ✅; uygulama tarafı Faz 4'te yapıldı ([#48](https://github.com/erenbag/stock-market-game/issues/48)).
- ✅ 3.6 Başarısız yayın çalışmasında otomatik issue ([#49](https://github.com/erenbag/stock-market-game/issues/49)).
- ✅ 3.7 Durum dosyası yedeği ve geri yükleme denemesi ([#50](https://github.com/erenbag/stock-market-game/issues/50)).
- ✅ 3.8 Runbook: "yayın durdu, ne yaparım" ([#51](https://github.com/erenbag/stock-market-game/issues/51)).
- Supabase duraklatma önlemi Faz 7'dedir (7.5, [#54](https://github.com/erenbag/stock-market-game/issues/54)).

**Gereksinimler:** FR-19; NFR-04, 05, 06, 14. **Güvenlik:** `guvenlik.md` > Depo ve CI (Faz 3), STRIDE satırları Actions, durum, yayın dosyaları. **Yayın/işletme:** `publish.yml` her 6 saatte çalışır; izleme 3.4 + 3.6; geri yükleme 3.7; olay yönetimi 3.8.
**Kapı:** çıkışta bir `workflow_dispatch` denemesi çıktıyı URL'den doğrular ve runbook'taki kurtarma adımları denenmiş olur.

---

## Faz 4: Flutter iskeleti

**Bitiş ölçütü:** telefonda canlı akan piyasa görünüyor (10 sn'de bir değişen fiyatlar), internet kesilince son veriyle devam ediyor.
**Test yaklaşımı:** veri katmanı birim testleri (sahte HTTP), `ServerClock` testi, widget testleri (sekmeler, piyasa listesi), Figma'daki ekranlarla golden testler, gerçek telefonda elle deneme.

- ✅ 4.1 Veri katmanı: `MarketRepository` (manifest → pencere → mumlar/haber indir, diske önbellekle), `ServerClock` (HTTP `Date` farkı).
- ✅ 4.2 Oynatıcı: `MarketPlayback.priceAt(companyId, DateTime now) -> int` (kuruş), 10 sn'de bir yayın.
- ✅ 4.3 Ekranlar: alt sekmeler (Ofis, Eğitim, Profil); ofis arka planı + monitör dokunma alanı; monitör içinde Piyasa/Haber/Portföy sekmeleri, "← Ofis"; geçiş ≤ 0,5 sn.
- ✅ 4.4 Hisse ekranı: fiyat, değişim, grafik (1G/1H/1A/Tümü), AL/SAT (bu fazda pasif), sağ üstte Haber düğmesi.
- ✅ 4.5 Çevrimdışı: önbellekteki son veri; pencere bittiyse "veri güncel değil" bandı.
- ✅ 4.6 Erişilebilirlik kontrolü ([#52](https://github.com/erenbag/stock-market-game/issues/52)).
- ✅ 4.7 Uygulama sürüm numarası ([#57](https://github.com/erenbag/stock-market-game/issues/57)).
- ✅ 4.8 Çökme raporlama kararı: kişisel veri toplamayan çözüm ya da yalnızca Play Console Android vitals; ADR ile ([#53](https://github.com/erenbag/stock-market-game/issues/53)).

**Gereksinimler:** FR-01, 03, 16, 17; NFR-01, 02, 03, 04, 09, 11, 12. **Güvenlik:** MASVS Faz 4 (ağ, platform). **Yayın/işletme:** iç sürüm APK'sı; sürüm numarası Profil'de (4.7); çökme izleme yaklaşımı 4.8'e göre.
**Kapı:** NFR-01/02/04/09 ölçüm yöntemleri bu faz planında yazılı ve ölçülmüş (kayıt: `gereksinimler.md` > Faz 4 ölçüm kaydı, Samsung Galaxy A36 5G).

## Faz 5: İşlem

**Bitiş ölçütü:** 100.000 TL ile hisse ve fon alınıp satılıyor, komisyon kesiliyor, zarar kes tetikleniyor, temettü nakde ekleniyor; uygulama kapatılıp açılınca her şey yerinde.
**Test yaklaşımı:** saf Dart para hesabı ve alan modeli (`trade_math.dart`, `account.dart`) için kapsamlı birim testleri; yerel kayıt için gidiş-dönüş testi; zarar kes ve temettünün geriye dönük uygulanması için zaman yolculuğu testleri.

- ✅ 5.1 Alan modeli: `AccountState` (nakit, pozisyonlar, ortalama maliyet, açık emirler), para hesabı `trade_math.dart`, emir `LedgerStore.tradeStock` (tam adet, komisyon = tutar × `commission_rate`, kuruşa yuvarlama), ret kodları `TradeError` ([#31](https://github.com/erenbag/stock-market-game/issues/31)).
- ✅ 5.2 AL/SAT penceresi: eldeki adet, tutar + komisyon önizlemesi, risk göstergesi (alım sonrası portföydeki pay), pay %50'yi aşınca "Emin misin?" (`concentration_warn_share`; [#32](https://github.com/erenbag/stock-market-game/issues/32)).
- ✅ 5.3 Zarar kes ([#33](https://github.com/erenbag/stock-market-game/issues/33)): emir kaydı (adet + tetik fiyatı). Gerçek hayattaki gibi: fiyat tetiğe değince ya da altına inince emir piyasa emrine döner ve pozisyon (belirtilen adet) o tick'in fiyatından satılır; fiyat boşlukla tetiğin altına düştüyse satış daha düşük fiyattan olur (kayma). Uygulama kapalıyken tetiklendiyse açılışta, tetiklendiği tick'in fiyatıyla uygulanır; tick dosyası yoksa saatlik, sonra günlük mumdan yaklaşık fiyatla. Hisse başına tek etkin emir; tam satış emri iptal eder. Test: boşluklu düşüşte satış fiyatı < tetik.
- ✅ 5.4 Fonlar: emirden sonraki ilk günlük fiyattan alım-satım, bekleyen emir ve iptal, risk değeri ([ADR-0011](adr/0011-forward-priced-fund-orders.md), [#34](https://github.com/erenbag/stock-market-game/issues/34)).
- ✅ 5.5 Temettü: hak kullanım anında eldeki adet × tutar; açılışta kaçırılanlar uygulanır ([#35](https://github.com/erenbag/stock-market-game/issues/35)).
- ✅ 5.6 Portföy ekranı: maliyet, kâr/zarar, dağılım, bekleyen fon emirleri, son 20 hareket ([#36](https://github.com/erenbag/stock-market-game/issues/36)).
- ✅ 5.7 Yerel kayıt (`drift`/SQLite) + şema sürümü ve göç öncesi yedek ([#37](https://github.com/erenbag/stock-market-game/issues/37)).

Veri modeli [`veri-modeli.md`](veri-modeli.md)'ne dayanır (2026-12-23'te kesinleşti; uzun kapalılıkta zarar kes mum yedeğiyle bulunur). Göç testleri (§8, `SchemaVerifier`) ve defter değişmezlik testleri (T-01...T-30, A-1...A-13) #31-#37'nin kabul ölçütüdür.

**Sonraki fazlara devreden kararlar** (gerekçe: [Faz 5 planı](superpowers/plans/2026-12-23-faz-5-islem.md) > Alan denetimi ve Kararlar):

- Faz 6: temettü her seviyede ödenir; 2. seviyede neyin açılacağı (dersi ve gösterimi) Faz 6 planında sorulur. Seviye için geçmiş portföy değeri ayrı tabloda tutulmaz; `trades`, günlük mum ve NAV'dan kurulur. Takas süresi, stopaj, günlük fiyat sınırı ve seans saatleri oyunda yoktur; derslerde "Unutma: gerçek hayatta" notu olur.
- Faz 7: Android yedeği kapalıdır, hesap gelince yeniden değerlendirilir ([`guvenlik.md`](guvenlik.md) > Yedekleme). "Sen yokken" özetinin verisi defterdedir. Piyasa sıfırlanırsa (`genesis --force`) uygulama bunu fark eder, eski defteri saklar ve yeni defter açar (#81, [`runbook.md`](runbook.md) 13.1).

**Gereksinimler:** FR-04, 05, 06, 07, 08; NFR-13. **Güvenlik:** MASVS Faz 5 (depolama). **Yayın/işletme:** iç sürüm; şema sürümü ve göç yedeği (`VACUUM INTO`) cihazda.

## Faz 6: Haber ve eğitim

**Önce 6a (motor):** yeni haber modeli ([plan](superpowers/plans/2026-12-23-faz-6a-haber-modeli.md), [ADR-0012](adr/0012-news-effect-at-once.md)). İlk PR (#87) modeli uykuda getirdi, ikincisi geçiş anını yazdı: 2026-12-28 00.00 UTC (Türkiye 03.00). Durum sürüm 3'ü getirdiği için geri alınmaz ([`runbook.md`](runbook.md) 15).

**Durum (2026-12-25):** 6.1-6.5'in kodu `worktree-phase-6-education` dalında bitti. Açık olanlar:

- telefonda ölçüm ve deneme (NFR-01, NFR-02, TalkBack, Faz 5 sürümünün üstüne kurulum), PR (önce Faz 5, PR #80, birleşir);
- küçük ve büyük ofis görselleri: dosyaları gelene kadar 2. ve 3. seviyede ev masası görünür (`office_picture.dart`);
- yayın şartı: `haber` ve `tuzak-soylenti` dersleri yeni haber modelini anlatır. Bu dersleri taşıyan sürüm oyunculara en erken model geçişinden **7 gün sonra** (4 Ocak 2027) verilir: eski modelin söylentileri 7 gün listede kalır ve sonuçları hiç gelmez.

**Bitiş ölçütü:** haber akışı ve şirket haberleri görünüyor; 1-3. seviye dersleri tamamlanabiliyor; ölçütler sağlanınca seviye atlanıyor ve ofis değişiyor.
**Test yaklaşımı:** seviye kuralları için saf birim testleri (`LevelRules.evaluate(portfolioHistory) -> Level`), ders içeriği için içerik doğrulama testi (her dersin anlatım/örnek/mini görevi var, "Unutma: gerçek hayatta" notu gereken derslerde var), widget testleri.

- ✅ 6.1 Haber ekranı ve hisse ekranındaki Haber düğmesi (okunmamış noktası); haber metni `template_id` + `params`'tan ARB ile kurulur ([#38](https://github.com/erenbag/stock-market-game/issues/38)). Test: bilinmeyen `template_id` gelirse uygulama çökmez, genel bir metin gösterir.
- ✅ 6.2 Ders içeriği (`app/assets/lessons/tr/*.json`; İngilizce sonra `en/`): 1-3. seviye konuları dokümandaki tabloya göre, 17 ders; hepsi her seviyede okunabilir; ilk karşılaşmada geçilebilir pop-up; Eğitim sekmesinde tamamlanma oranı ([#39](https://github.com/erenbag/stock-market-game/issues/39)).
- ✅ 6.3 Seviye: atlama şartı (portföy hedefi + süre + tek hisseye yığmama + bulunulan seviyenin dersleri), unvan geri alınmaz ([#40](https://github.com/erenbag/stock-market-game/issues/40), [#20](https://github.com/erenbag/stock-market-game/issues/20)). Rakamlar `config/levels.json`'dadır; `scripts/sync_config.py` onlardan `app/lib/config/level_rules.g.dart` dosyasını üretir. Yığmama sınırı oradaki `max_stock_share`'dir; bugün Faz 5'teki `concentration_warn_share` ile aynı değerdedir (0,5), ama ayrı ayardır.
- 6.4 Ofis değişimi: Ev masası → Küçük ofis → Büyük ofis görselleri (son ikisi eksik); ✅ seviye kilitleri: zarar kes, sektör fonu alımı ve mum grafiği 2. seviyede, göstergeler ve değer tablosu 3. seviyede açılır. Aracın seviyesi config'te değil koddadır: `app/lib/domain/level_rules.dart` > `requiredLevel` ([#41](https://github.com/erenbag/stock-market-game/issues/41)).
- ✅ 6.5 Mum grafiği (2. seviye) ve göstergeler (3. seviye): ortalama ve RSI uygulamada mumlardan hesaplanır (gösterge fiyat üretmez, kuralı bozmaz); şirket değer tablosu (F/K, PD/DD) motorun bilanço dosyasından ([#42](https://github.com/erenbag/stock-market-game/issues/42)).

**Gereksinimler:** FR-09, 10, 11, 12; NFR-10. **Güvenlik:** MASVS Faz 6 ([`guvenlik.md`](guvenlik.md)); dersler yatırım tavsiyesi içermez (`CLAUDE.md` kuralı, içerik doğrulama testi). **Yayın/işletme:** iç sürüm; ders içeriği uygulamayla gelir, ayrı yayın kanalı yok.

## Faz 7: Hesap ve yayın

Ayrıntılı plan: [`2026-12-25-faz-7-hesap-yayin.md`](superpowers/plans/2026-12-25-faz-7-hesap-yayin.md) (onaylandı 2026-12-25). Üç bölümdür:

- **A, yayın hazırlığı:** tur, "Sen yokken" özeti, misafir uyarısı, bozuk defter ve piyasa sıfırlama, yayın imzası, gizlilik sayfası.
- **B, yayın:** iç test, kapalı test, mağaza. Kapalı test ve ilk mağaza sürümü **hesapsız** çıkar.
- **C, hesap:** sonraki sürüm. Google ile giriş, ilerlemenin kopyası ve geri yükleme ([ADR-0013](adr/0013-guest-without-server-identity.md)). İptal değildir; yurt dışına veri aktarımının hukuki dayanağı uzmana sorulmadan başlamaz.

**Bitiş ölçütü:** A ve B: misafir oynuyor, kapalı test (12 kişi, 14 gün) tamamlanmış, oyun mağazada. C: isteyen hesap açıp ilerlemesini yeni telefona taşıyor.
**Test yaklaşımı:** özet, tur ve arşiv için birim ve widget testleri; yerel Supabase CLI ile entegrasyon ve RLS testleri; misafir → hesap geçişinde veri kaybı olmadığı testi; kapalı testte geri bildirim.

- 7.1 Misafire tek seferlik silme uyarısı (A); Supabase Auth ile Google girişi (C; [#43](https://github.com/erenbag/stock-market-game/issues/43)).
- 7.2 İlerlemenin kopyası (C): defterin SQLite dosyası, Supabase Postgres'te tek satır, RLS ile.
- 7.3 "Sen yokken" özeti, 2 dakikalık ilk tur (ilk alımı yaptırır) (A; [#45](https://github.com/erenbag/stock-market-game/issues/45)).
- 7.4 Gizlilik politikası, yaş derecelendirmesi, Play Console, kapalı test, mağaza yayını ([#46](https://github.com/erenbag/stock-market-game/issues/46)). Kapalı test için 12 testçi bulma süreci bu işin parçasıdır (risk R9).
- 7.5 Supabase duraklatma önlemi (C; [#54](https://github.com/erenbag/stock-market-game/issues/54)).
- 7.6 Hesap ve veri silme akışı, KVKK aydınlatma metni (C; [#55](https://github.com/erenbag/stock-market-game/issues/55)).
- 7.7 Aşamalı dağıtım, geri alma planı ve yayın kontrol listesi ([#56](https://github.com/erenbag/stock-market-game/issues/56)).
- RLS testleri yerel Supabase CLI ile 7.2'nin kabul ölçütüdür ([#44](https://github.com/erenbag/stock-market-game/issues/44)).

**Gereksinimler:** FR-13, 14, 15; NFR-07, 08, 12. **Güvenlik:** MASVS Faz 7; STRIDE Supabase satırı. **Yayın/işletme:** Play kapalı test, aşamalı dağıtım ve geri alma (7.7), Supabase duraklatma önlemi (7.5).
**Kapı:** kapalı test başlamadan gizlilik politikası hazır; hesaplı sürüm yayımlanmadan veri silme akışı hazır.

---

## Risk kaydı

Olasılık / etki: D düşük, O orta, Y yüksek. Her fazın çıkış kapısında gözden geçirilir.

| # | Risk | Ol. | Etki | Önlem | Faz |
| --- | --- | --- | --- | --- | --- |
| R1 | Supabase ücretsiz proje hareketsizlikte duraklar | O | O | Düzenli hafif sorgu; istemci yerel ilerlemeyle devam eder ([#54](https://github.com/erenbag/stock-market-game/issues/54)) | 7 |
| R2 | Actions zamanlaması gecikir ya da repo 60 gün hareketsizse zamanlama devre dışı kalır | O | Y | 6 saat tampon; durum commit'i hareketsizliği önler (3.1); bayat manifest ve başarısız çalışma uyarısı (3.4, [#49](https://github.com/erenbag/stock-market-game/issues/49)); runbook ([#51](https://github.com/erenbag/stock-market-game/issues/51)) | 3 |
| R3 | `STATE_KEY` ya da durum dosyası kaybı: piyasa devam ettirilemez | D | Y | Yedek ve geri yükleme denemesi ([#50](https://github.com/erenbag/stock-market-game/issues/50)); anahtarın çevrimdışı yedeği; en kötü hâlde yeni genesis (piyasa sıfırlanır) | 3 |
| R4 | Python ya da kütüphane sürümü/işletim sistemi farkıyla belirlenimin bozulması | D | Y | Altın test, sabit Python 3.12 ve aynı runner türü; çapraz işletim sistemi denetimi ([#11](https://github.com/erenbag/stock-market-game/issues/11)) | 3 |
| R5 | Yayınlanan dosyaların değiştirilmesi (imza yok) | D | Y | Dosya imzası ve uygulamada doğrulama ([#48](https://github.com/erenbag/stock-market-game/issues/48)); o zamana dek şema doğrulama | 3, 4 |
| R6 | Pages boyut/trafik sınırları ya da Actions kotası | D | O | Eski pencereleri sil (3.2); NFR-04 boyut ölçümü; barındırma değiştirmek ADR-0002'yi günceller | 3 |
| R7 | Uzun kapalılıkta zarar kes/temettü tetik fiyatı dosyada yok | O | O | Zarar kes için mum yedeği ([`veri-modeli.md`](veri-modeli.md) §7); temettü dosyada 400 gün durur | 5 |
| R8 | Play politikası: finans temalı uygulama, yaş sınırı | O | Y | Gerçek para/tavsiye yok, 13+ (NFR-08); politika taraması ve gizlilik politikası ([#46](https://github.com/erenbag/stock-market-game/issues/46)) | 7 |
| R9 | Kapalı test için 12 testçi bulunamaması (14 gün) | O | O | Erken davet listesi; 7.4 başında başlanır, takvime pay bırakılır | 7 |
| R10 | Tek geliştirici: zaman darlığı, kapsam kayması, kişi bağımlılığı | Y | O | Kanban sınırı 2, kapsam kuralı ([`surec.md`](surec.md)); her şey yazılı ve depoda | tümü |
| R11 | Korumalı `main`'e iş akışı durumu yazamaz (PR + zorunlu kontroller şart) | Y | Y | Durum korumasız `engine-state` dalına commit'lenir, Pages ayrıca dağıtılır (3.1, [ADR-0003](adr/0003-encrypted-state-in-repo.md), [#22](https://github.com/erenbag/stock-market-game/issues/22)) | 3 |

## Kararlar (2026-12-15)

| # | Konu | Karar | ADR |
| --- | --- | --- | --- |
| 1 | Barındırma | GitHub Pages | [ADR-0002](adr/0002-github-pages.md) |
| 2 | Durum dosyası | Şifrelenip repoya commit edilir (AES-GCM, anahtar `STATE_KEY` GitHub Secrets'ta) | [ADR-0003](adr/0003-encrypted-state-in-repo.md) |
| 3 | Gelecek fiyatlar dosyada | Lig gelene kadar kabul | [ADR-0006](adr/0006-future-data-in-files-client-clips.md) |
| 4 | Tick aralığı | 10 sn | — |
| 5 | Grafik süreleri | 1G = 24 saat (1 dk mum), 1H = 7 gün, 1A = 30 gün (1 sa mum), Tümü = günlük | [ADR-0006](adr/0006-future-data-in-files-client-clips.md) |
| 6 | Komisyon | Alışta ve satışta ayrı ayrı binde 1, alt sınır yok, fonlarda da aynı | [ADR-0005](adr/0005-integer-kurus-micro-units.md) |
| 7 | Adet | Hisselerde tam adet, fonlarda kesirli pay (6 ondalık) | [ADR-0005](adr/0005-integer-kurus-micro-units.md) |
| 8 | Zarar kes | Gerçek hayattaki gibi: tetiklenince piyasa emri, o anki fiyattan çıkış (kayma olabilir); kapalıyken tetiklendiyse açılışta geriye dönük | — |
| 9 | Paket kimliği | `io.github.erenbag.stockgame` | — |
| 10 | Yaş | Play Console'da 13+; içerik herkese uygun | — |
| 11 | Geliştirici | Tek kişi; motor ve uygulama sırayla | [ADR-0009](adr/0009-kanban-tdd-short-branches.md) |
| 12 | Şirket adları | 20 ad + 5 sektör Faz 2 planında önerilir, gerçek BIST adlarıyla çakışma kontrol edilir, onaya sunulur | — |
| 13 | Dil | İlk sürüm Türkçe, baştan iki dile hazır; İngilizce sonraki sürümde. Repo adı `stock-market-game` | — |

Not: Faz 7 için Firebase yerine Supabase seçildi ([ADR-0008](adr/0008-supabase-instead-of-firebase.md)); `tasarim.md`'deki Firebase önerisinin yerini alır. Misafirin sunucuda kimliği yoktur, ilk sürüm hesapsız çıkar ([ADR-0013](adr/0013-guest-without-server-identity.md)). Motor mimarisi ve sunucusuz ilk sürüm: [ADR-0001](adr/0001-static-files-scheduled-engine.md), [ADR-0004](adr/0004-counter-rng-deterministic-engine.md); yerel veritabanı: [ADR-0007](adr/0007-on-device-sqlite-drift.md). Genel görünüm: `docs/mimari.md`.

## Açık sorular

Şimdilik yok. Seviye atlama şartları 2026-12-23'te kararlaştırıldı ([Faz 6 planı](superpowers/plans/2026-12-23-faz-6-haber-egitim.md) > Kararlar); lig kuralları 2. aşamada sorulacak.
