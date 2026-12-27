# Veri modeli (cihaz SQLite + Supabase)

> **Durum: Cihaz veritabanı kesinleşti (2026-12-23, Faz 5 planı onayı).** Kodda şema v2 vardır (Faz 6; §3, §4, §5, §8). §10'un (Supabase, Faz 7 Bölüm C, ilk yayından sonra) SQL'i yerelde denenmiştir; oradaki kopya, birleştirme ve geri yükleme kuralları hâlâ taslaktır. Değişiklik önce burada yapılır.

Bu doküman "oyuncunun parası, işlemleri ve ilerlemesi nerede, hangi kısıtla ve hangi işlem sınırıyla saklanır" sorusuna cevap verir. Gerekçeler: para ve yuvarlama kuralı [ADR-0005](adr/0005-integer-kurus-micro-units.md), yerel veritabanı [ADR-0007](adr/0007-on-device-sqlite-drift.md), bulut [ADR-0008](adr/0008-supabase-instead-of-firebase.md) ve [ADR-0013](adr/0013-guest-without-server-identity.md), fon emri fiyatı [ADR-0011](adr/0011-forward-priced-fund-orders.md). Gereksinimler: `docs/gereksinimler.md` (FR-04…FR-08, FR-13, FR-14, FR-17, NFR-07, NFR-13).

## 1. Temel kurallar

- **Tek gerçek kaynak cihazdır.** Al-sat telefonda olur, kayıt yerel SQLite'tır (drift). Supabase Faz 7'de yalnızca yedek ve taşımadır.
- **Para tam sayıdır.** Bütün tutarlar `INTEGER` kuruş (`*_kurus`); hisse adedi tam sayı; fon payı `INTEGER` mikro-pay (10⁻⁶ pay); NAV `INTEGER` `nav_e4`. Şemada `REAL` sütun yoktur.
- **Defter değişmez.** `cash_ledger`, `trades`, `dividend_payouts`, `level_events`, `lesson_progress` ve `lesson_popups` yalnızca eklenir; güncelleme ve silme tetikleyiciyle reddedilir. Düzeltme ters kayıtla yapılır; yalnızca temettü satırı ters çevrilebilir, işlemler kesindir. Emirler (`stop_orders`, `fund_orders`) silinmez; yalnız açık durumdan kapalı duruma bir kez geçer.
- **Bağlar veritabanında da denetlenir.** Defter satırının tutarı bağlı olduğu işlemin ya da temettünün tutarına eşit olmak zorundadır (tetikleyici); iş hesabı (komisyon, pay) uygulamadadır, tetikleyicide değil.
- **Fiyat saklanmaz.** Fiyat, mum, haber, bilanço, temettü takvimi ve NAV indirilen dosyalardan okunur (`docs/plan.md` > Çıktı dosyaları). Veritabanında yalnızca bir işlemin gerçekleştiği fiyat kayıt olarak durur.
- **Bloke tutar saklanmaz, hesaplanır.** Bekleyen fon alımlarının `amount_kurus + komisyon` toplamıdır. **Kullanılabilir nakit = bakiye − bloke.** Bekleyen fon satışındaki pay ikinci kez satılamaz.
- **Zaman piyasa zamanıdır.** "Şimdi" `ServerClock.nowMs()`'tir. Defterdeki her an, indirilen verideki bir tick, mum ya da NAV anıdır. Olayların işlendiği son an `market_cursor`'da durur ve geri gitmez.

## 2. Dosyadan okunan değerler ve hesaplar

Motor fiyatı zaten kuruş tamsayı yayımlar; uygulamada ondalıktan dönüşüm yoktur.

| Değer | Kaynak (şema v1) | Birim |
| --- | --- | --- |
| Hisse fiyatı | `ticks/<start_ms>.json.gz`: `prices[id][i]`, an = `start_ms + i·step_ms`; işlem tick'i `i = floor((now − start_ms) / step_ms)`. Tick dosyaları yaklaşık son 2 günü ve önümüzdeki pencereyi kapsar | kuruş |
| Mum (zarar kes yedeği) | `candles/1h` (son 31 gün), `candles/1d` (tümü) | kuruş |
| Fon NAV | `funds.json`: `{fund_id: [[day_ms, nav_e4]]}`. Değerleme: `day_ms ≤ now` olan en son NAV. Emir: emirden sonraki ilk NAV (§7) | TL × 10⁴ |
| Temettü | `corporate.json` > `dividends`: `company_id`, `ex_ms`, `amount_per_share_kurus`; `announce_ms`'ten 400 gün sonrasına kadar dosyada kalır (ex = duyuru + 2 gün → ex'ten sonra ≈ 398 gün) | kuruş/hisse |
| Bilanço (Faz 6: haber ve değer tablosu) | `corporate.json` > `earnings`: `company_id`, `time_ms`, `net_income_kurus` (negatif olabilir), `book_value_per_share_kurus`; hisse sayısı `universe.json` > `shares_outstanding` | kuruş |
| Başlangıç parası | `GameConfig.startingCashKurus` (`config/game.json` > `starting_cash` × 100) | kuruş |
| Komisyon oranı | `GameConfig.commissionPpm` (milyonda; 1000 = binde 1) | ppm |
| Yoğunlaşma eşiği | `GameConfig.concentrationWarnBp` (on binde; 5000 = %50) | baz puan |

Hesaplar; yuvarlama yönü (`half_up`, `floor`) ADR-0005'teki kuraldır, burada yalnızca nerede uygulandığı yazılır. 2⁶³'ü aşabilecek ara çarpımlar `BigInt` ile yapılır; sonuç `int`'e sığmazsa işlem reddedilir.

| Hesap | Formül |
| --- | --- |
| Hisse brüt tutar | `gross_kurus = qty × price_kurus` |
| Komisyon (alış ve satış ayrı, fonda da aynı, alt sınır yok) | `commission_kurus = half_up(gross_kurus × commission_ppm / 1 000 000)` |
| Fon alımı (`amount_kurus` girilir) | `qty = floor(amount_kurus × 10⁸ / nav_e4)` mikro-pay; `gross_kurus = amount_kurus` |
| Fon satışı (`qty` mikro-pay girilir) | `gross_kurus = half_up(qty × nav_e4 / 10⁸)` |
| Satışta düşen maliyet (ortalama maliyet, alış komisyonu dahil) | `removed_cost = half_up(cost_basis_kurus × sell_qty / qty)`; tamamı satılırsa `cost_basis_kurus` |
| Pozisyon değeri | hisse: `qty × fiyat`; fon: `half_up(qty × nav_e4 / 10⁸)` |
| Portföy değeri | `bakiye + Σ pozisyon değeri` (bloke tutar bakiyenin içindedir) |
| Yoğunlaşma uyarısı | Alım sonrası bu hissenin değeri, alım sonrası portföy değerinin `concentration_warn_bp` payını **aşarsa** "Emin misin?" sorulur; alım engellenmez |
| F/K (Faz 6, yalnız gösterim) | `half_up(fiyat × hisse sayısı / (son 4 bilançonun net kârı × 13))`; 4 bilanço yoksa ya da toplam `≤ 0` ise yok |
| PD/DD (Faz 6, yalnız gösterim) | `half_up(fiyat / son defter değeri)`; bilanço yoksa ya da değer 0 ise yok |

Oranlar iki ondalığa yuvarlanır ve saklanmaz. Temettü maliyeti düşürmez; ayrı gelir olarak görünür.

## 3. ER diyagramı

```mermaid
erDiagram
    meta ||--|| cash_ledger : "initial satırı"
    meta ||--|| market_cursor : "ilk açılış"
    trades ||--|{ cash_ledger : "trade_id"
    dividend_payouts ||--o| cash_ledger : "dividend_id (paid)"
    cash_ledger ||--o| cash_ledger : "reverses_id"
    stop_orders ||--o| trades : "stop_order_id"
    fund_orders ||--o| trades : "fund_order_id"
    trades }o--|| positions : "instrument_id (türetilir)"
    progress ||--o{ lesson_progress : ""
    progress ||--o{ level_events : "level (tetikleyici)"
    lesson_popups
```

Yabancı anahtarlar tek yönlüdür: işlem emrine bağlanır, emir işleme bağlanmaz (döngü yok). Emir ile işlemin tutarlılığını A-8 denetler. `level_events` ve `lesson_popups` şema v2 ile geldi (Faz 6); yabancı anahtarları yoktur, seviyenin olaylarla uyumunu tetikleyiciler ve A-14 denetler.

## 4. Tablolar (SQLite DDL)

Bu bölümdeki iki SQL bloğu `app/lib/data/ledger/ledger.drift` dosyasının metnidir. `AS …Row` eki SQLite'ın değil drift'in sözdizimidir (üretilen Dart satır sınıfının adı; `domain/account.dart`'taki `Position` gibi adlarla çakışmasın); veritabanına yazılmaz. Bağlantı `LedgerDatabase.open(file)` ile, drift `NativeDatabase.createInBackground(file)` üzerinden kurulur. Her açılışta `beforeOpen` içinde `PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON; PRAGMA recursive_triggers=ON;` çalışır. Bunlar drift'in `setup` işlevinde değildir: `setup` sürüm denetiminden önce çalışır ve WAL'a geçiş daha yeni sürümün dosyasını değiştirirdi; `beforeOpen` bellek içi test veritabanında da geçerlidir. SQLite WAL'a geçemezse (dosya sistemi desteklemiyorsa) dosya önceki günlük kipinde (`delete`) kullanılmaya devam eder: `synchronous=FULL` ile o da kalıcıdır, yalnız daha yavaştır; hata sayılmaz, geçerli kip `LedgerDatabase.journalMode`'dadır. Tablolar ve `user_version` tek işlemde oluşturulur. `recursive_triggers` olmadan `INSERT OR REPLACE` eski satırı silme tetikleyicilerini çalıştırmadan siler. Uygulamada **tek bağlantı** vardır; bütün yazmalar ondan sırayla geçer. SQL her zaman parametrelidir. Bütün tablolar `STRICT`'tir: `INTEGER` sütuna `0.5` ya da sayı olmayan metin yazılamaz.

```sql
-- Single row: install identity (random, not personal) and schema mirror.
CREATE TABLE meta (
  id                  INTEGER PRIMARY KEY CHECK (id = 1),
  schema_version      INTEGER NOT NULL CHECK (schema_version >= 1), -- = PRAGMA user_version
  install_id          TEXT    NOT NULL,                              -- UUID v4
  created_ms          INTEGER NOT NULL,                              -- market time
  starting_cash_kurus INTEGER NOT NULL CHECK (starting_cash_kurus > 0)
) STRICT AS MetaRow;

-- Last tick up to which market events have been applied. Never moves back.
CREATE TABLE market_cursor (
  id         INTEGER PRIMARY KEY CHECK (id = 1),
  applied_ms INTEGER NOT NULL
) STRICT AS MarketCursorRow;

CREATE TABLE stop_orders (
  id                  INTEGER PRIMARY KEY AUTOINCREMENT,
  client_order_id     TEXT    NOT NULL UNIQUE,
  instrument_id       TEXT    NOT NULL,         -- stocks only
  qty                 INTEGER NOT NULL CHECK (qty > 0),
  trigger_price_kurus INTEGER NOT NULL CHECK (trigger_price_kurus > 0),
  status              TEXT    NOT NULL CHECK (status IN ('active','triggered','cancelled','void')),
  created_ms          INTEGER NOT NULL,
  closed_ms           INTEGER,
  CHECK ((status = 'active') = (closed_ms IS NULL))
) STRICT AS StopOrderRow;
CREATE UNIQUE INDEX one_active_stop ON stop_orders(instrument_id) WHERE status = 'active';

-- Fund orders wait for the first NAV after created_ms.
CREATE TABLE fund_orders (
  id              INTEGER PRIMARY KEY AUTOINCREMENT,
  client_order_id TEXT    NOT NULL UNIQUE,
  fund_id         TEXT    NOT NULL,
  side            TEXT    NOT NULL CHECK (side IN ('buy','sell')),
  amount_kurus    INTEGER CHECK (amount_kurus > 0),   -- buy: gross amount
  qty             INTEGER CHECK (qty > 0),            -- sell: micro-units
  status          TEXT    NOT NULL CHECK (status IN ('pending','filled','cancelled','void')),
  created_ms      INTEGER NOT NULL,
  closed_ms       INTEGER,
  CHECK ((side = 'buy')  = (amount_kurus IS NOT NULL)),
  CHECK ((side = 'sell') = (qty IS NOT NULL)),
  CHECK ((status = 'pending') = (closed_ms IS NULL))
) STRICT AS FundOrderRow;

CREATE TABLE trades (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  client_order_id  TEXT    NOT NULL UNIQUE,      -- UUID v4 (user), 'stop:<id>' or 'fund:<id>'
  time_ms          INTEGER NOT NULL,             -- market time of the priced tick / NAV day_ms
  instrument_kind  TEXT    NOT NULL CHECK (instrument_kind IN ('stock','fund')),
  instrument_id    TEXT    NOT NULL,
  side             TEXT    NOT NULL CHECK (side IN ('buy','sell')),
  qty              INTEGER NOT NULL CHECK (qty > 0),  -- shares or fund micro-units
  price_kurus      INTEGER CHECK (price_kurus > 0),
  nav_e4           INTEGER CHECK (nav_e4 > 0),
  gross_kurus      INTEGER NOT NULL CHECK (gross_kurus > 0),
  commission_kurus INTEGER NOT NULL CHECK (commission_kurus >= 0),
  source           TEXT    NOT NULL CHECK (source IN ('user','stop_loss')),
  stop_order_id    INTEGER UNIQUE REFERENCES stop_orders(id),
  fund_order_id    INTEGER UNIQUE REFERENCES fund_orders(id),
  CHECK ((instrument_kind = 'stock') = (price_kurus IS NOT NULL AND nav_e4 IS NULL)),
  CHECK ((instrument_kind = 'fund')  = (nav_e4 IS NOT NULL AND price_kurus IS NULL)),
  CHECK (instrument_kind = 'fund' OR gross_kurus = qty * price_kurus),
  CHECK ((instrument_kind = 'fund') = (fund_order_id IS NOT NULL)),
  CHECK ((source = 'stop_loss') = (stop_order_id IS NOT NULL)),
  CHECK (source = 'user' OR (side = 'sell' AND instrument_kind = 'stock'))
) STRICT AS TradeRow;

-- One row per processed dividend event; 'skipped' = zero amount, recorded for idempotency.
CREATE TABLE dividend_payouts (
  id                     INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id             TEXT    NOT NULL,
  ex_ms                  INTEGER NOT NULL,
  status                 TEXT    NOT NULL CHECK (status IN ('paid','skipped')),
  qty_held               INTEGER NOT NULL CHECK (qty_held >= 0),
  amount_per_share_kurus INTEGER NOT NULL CHECK (amount_per_share_kurus >= 0),
  amount_kurus           INTEGER NOT NULL CHECK (amount_kurus = qty_held * amount_per_share_kurus),
  CHECK ((status = 'paid') = (amount_kurus > 0)),
  UNIQUE (company_id, ex_ms)                    -- one dividend is processed at most once
) STRICT AS DividendPayoutRow;

CREATE TABLE cash_ledger (
  id                  INTEGER PRIMARY KEY AUTOINCREMENT,
  time_ms             INTEGER NOT NULL,
  kind                TEXT    NOT NULL CHECK (kind IN
                        ('initial','buy','sell','commission','dividend','reversal')),
  amount_kurus        INTEGER NOT NULL CHECK (amount_kurus <> 0),
  balance_after_kurus INTEGER NOT NULL CHECK (balance_after_kurus >= 0), -- cash never negative
  trade_id            INTEGER REFERENCES trades(id),
  dividend_id         INTEGER UNIQUE REFERENCES dividend_payouts(id),
  reverses_id         INTEGER UNIQUE REFERENCES cash_ledger(id),
  CHECK ((kind IN ('buy','sell','commission')) = (trade_id IS NOT NULL)),
  CHECK ((kind = 'dividend') = (dividend_id IS NOT NULL)),
  CHECK ((kind = 'reversal') = (reverses_id IS NOT NULL)),
  CHECK (kind <> 'initial' OR amount_kurus > 0)
) STRICT AS CashLedgerRow;
CREATE UNIQUE INDEX one_initial ON cash_ledger(kind) WHERE kind = 'initial';
CREATE UNIQUE INDEX one_row_per_trade_kind ON cash_ledger(trade_id, kind) WHERE trade_id IS NOT NULL;

-- Cache of what trades imply; mutable, checked by audit A-3.
CREATE TABLE positions (
  instrument_id    TEXT    PRIMARY KEY,         -- company and fund ids are unique across universe
  instrument_kind  TEXT    NOT NULL CHECK (instrument_kind IN ('stock','fund')),
  qty              INTEGER NOT NULL CHECK (qty >= 0),      -- oversell guard (2nd layer)
  cost_basis_kurus INTEGER NOT NULL CHECK (cost_basis_kurus >= 0),
  CHECK (qty > 0 OR cost_basis_kurus = 0)
) STRICT AS PositionRow;

CREATE TABLE progress (
  id    INTEGER PRIMARY KEY CHECK (id = 1),
  level INTEGER NOT NULL CHECK (level >= 1)
) STRICT AS ProgressRow;
CREATE TABLE lesson_progress (
  lesson_id    TEXT    PRIMARY KEY,
  completed_ms INTEGER NOT NULL
) STRICT AS LessonProgressRow;
CREATE TABLE level_events (            -- one row per title earned
  level       INTEGER PRIMARY KEY CHECK (level >= 2),
  attained_ms INTEGER NOT NULL         -- market time
) STRICT AS LevelEventRow;
CREATE TABLE lesson_popups (           -- shown once, opened or skipped
  lesson_id TEXT    PRIMARY KEY,
  seen_ms   INTEGER NOT NULL
) STRICT AS LessonPopupRow;
CREATE TABLE settings (           -- device-local preferences, never synced
  "key" TEXT PRIMARY KEY,
  value TEXT NOT NULL
) STRICT AS SettingRow;
```

**Tetikleyiciler:**

```sql
-- Append-only tables.
CREATE TRIGGER cash_ledger_no_update BEFORE UPDATE ON cash_ledger
BEGIN SELECT RAISE(ABORT, 'ledger_append_only'); END;
CREATE TRIGGER cash_ledger_no_delete BEFORE DELETE ON cash_ledger
BEGIN SELECT RAISE(ABORT, 'ledger_append_only'); END;
CREATE TRIGGER trades_no_update BEFORE UPDATE ON trades
BEGIN SELECT RAISE(ABORT, 'trades_append_only'); END;
CREATE TRIGGER trades_no_delete BEFORE DELETE ON trades
BEGIN SELECT RAISE(ABORT, 'trades_append_only'); END;
CREATE TRIGGER dividend_payouts_no_update BEFORE UPDATE ON dividend_payouts
BEGIN SELECT RAISE(ABORT, 'payouts_append_only'); END;
CREATE TRIGGER dividend_payouts_no_delete BEFORE DELETE ON dividend_payouts
BEGIN SELECT RAISE(ABORT, 'payouts_append_only'); END;
CREATE TRIGGER level_events_no_update BEFORE UPDATE ON level_events
BEGIN SELECT RAISE(ABORT, 'levels_append_only'); END;
CREATE TRIGGER level_events_no_delete BEFORE DELETE ON level_events
BEGIN SELECT RAISE(ABORT, 'levels_append_only'); END;
CREATE TRIGGER lesson_progress_no_update BEFORE UPDATE ON lesson_progress
BEGIN SELECT RAISE(ABORT, 'lessons_append_only'); END;
CREATE TRIGGER lesson_progress_no_delete BEFORE DELETE ON lesson_progress
BEGIN SELECT RAISE(ABORT, 'lessons_append_only'); END;
CREATE TRIGGER lesson_popups_no_update BEFORE UPDATE ON lesson_popups
BEGIN SELECT RAISE(ABORT, 'popups_append_only'); END;
CREATE TRIGGER lesson_popups_no_delete BEFORE DELETE ON lesson_popups
BEGIN SELECT RAISE(ABORT, 'popups_append_only'); END;

-- Running balance must equal previous balance + amount.
CREATE TRIGGER cash_ledger_balance BEFORE INSERT ON cash_ledger
WHEN NEW.balance_after_kurus IS NOT
     COALESCE((SELECT balance_after_kurus FROM cash_ledger ORDER BY id DESC LIMIT 1), 0)
     + NEW.amount_kurus
BEGIN SELECT RAISE(ABORT, 'ledger_balance_mismatch'); END;

-- Market time never goes backwards (compared with the last row).
CREATE TRIGGER cash_ledger_monotonic BEFORE INSERT ON cash_ledger
WHEN NEW.time_ms < COALESCE((SELECT time_ms FROM cash_ledger ORDER BY id DESC LIMIT 1), NEW.time_ms)
BEGIN SELECT RAISE(ABORT, 'ledger_time_backwards'); END;

CREATE TRIGGER market_cursor_monotonic BEFORE UPDATE ON market_cursor
WHEN NEW.applied_ms < OLD.applied_ms
BEGIN SELECT RAISE(ABORT, 'cursor_backwards'); END;
CREATE TRIGGER market_cursor_no_delete BEFORE DELETE ON market_cursor
BEGIN SELECT RAISE(ABORT, 'cursor_no_delete'); END;

-- A trade that fills an order must be what that order asked for, and the order still open.
CREATE TRIGGER trades_match_fund_order BEFORE INSERT ON trades
WHEN NEW.fund_order_id IS NOT NULL AND NOT EXISTS (
  SELECT 1 FROM fund_orders o
  WHERE o.id = NEW.fund_order_id AND o.status = 'pending'
    AND o.fund_id = NEW.instrument_id AND o.side = NEW.side
    AND ((o.side = 'buy'  AND NEW.gross_kurus = o.amount_kurus)
      OR (o.side = 'sell' AND NEW.qty = o.qty))
    AND NEW.time_ms > o.created_ms
    AND NEW.client_order_id = 'fund:' || o.id)
BEGIN SELECT RAISE(ABORT, 'trade_order_mismatch'); END;

CREATE TRIGGER trades_match_stop_order BEFORE INSERT ON trades
WHEN NEW.stop_order_id IS NOT NULL AND NOT EXISTS (
  SELECT 1 FROM stop_orders s
  WHERE s.id = NEW.stop_order_id AND s.status = 'active'
    AND s.instrument_id = NEW.instrument_id AND NEW.side = 'sell'
    AND NEW.qty <= s.qty AND NEW.price_kurus <= s.trigger_price_kurus
    AND NEW.time_ms > s.created_ms
    AND NEW.client_order_id = 'stop:' || s.id)
BEGIN SELECT RAISE(ABORT, 'trade_order_mismatch'); END;

-- Trade rows: amount and time must be what the referenced trade implies.
CREATE TRIGGER cash_ledger_matches_trade BEFORE INSERT ON cash_ledger
WHEN NEW.trade_id IS NOT NULL AND NOT EXISTS (
  SELECT 1 FROM trades t
  WHERE t.id = NEW.trade_id AND t.time_ms = NEW.time_ms
    AND NEW.amount_kurus = CASE
          WHEN NEW.kind = 'buy'        AND t.side = 'buy'  THEN -t.gross_kurus
          WHEN NEW.kind = 'sell'       AND t.side = 'sell' THEN  t.gross_kurus
          WHEN NEW.kind = 'commission'                     THEN -t.commission_kurus
        END)
BEGIN SELECT RAISE(ABORT, 'ledger_trade_mismatch'); END;

-- Dividend rows: amount and time must match a paid payout.
CREATE TRIGGER cash_ledger_matches_dividend BEFORE INSERT ON cash_ledger
WHEN NEW.dividend_id IS NOT NULL AND NOT EXISTS (
  SELECT 1 FROM dividend_payouts p
  WHERE p.id = NEW.dividend_id AND p.status = 'paid'
    AND p.ex_ms = NEW.time_ms AND p.amount_kurus = NEW.amount_kurus)
BEGIN SELECT RAISE(ABORT, 'ledger_dividend_mismatch'); END;

-- A reversal is the exact negation of the row it reverses. Only dividend rows can be
-- reversed: trades are final, and initial/reversal rows are never reversed.
CREATE TRIGGER cash_ledger_reversal BEFORE INSERT ON cash_ledger
WHEN NEW.kind = 'reversal' AND NOT EXISTS (
  SELECT 1 FROM cash_ledger r
  WHERE r.id = NEW.reverses_id AND r.kind = 'dividend'
    AND NEW.amount_kurus = -r.amount_kurus)
BEGIN SELECT RAISE(ABORT, 'reversal_mismatch'); END;

-- Stop orders: only active -> triggered | cancelled | void; other columns frozen.
CREATE TRIGGER stop_orders_transition BEFORE UPDATE ON stop_orders
WHEN OLD.status <> 'active' OR NEW.status = 'active'
  OR NEW.id IS NOT OLD.id OR NEW.client_order_id IS NOT OLD.client_order_id
  OR NEW.instrument_id IS NOT OLD.instrument_id OR NEW.qty IS NOT OLD.qty
  OR NEW.trigger_price_kurus IS NOT OLD.trigger_price_kurus
  OR NEW.created_ms IS NOT OLD.created_ms
BEGIN SELECT RAISE(ABORT, 'stop_order_transition'); END;
CREATE TRIGGER stop_orders_no_delete BEFORE DELETE ON stop_orders
BEGIN SELECT RAISE(ABORT, 'stop_orders_no_delete'); END;

-- Fund orders: only pending -> filled | cancelled | void; other columns frozen.
CREATE TRIGGER fund_orders_transition BEFORE UPDATE ON fund_orders
WHEN OLD.status <> 'pending' OR NEW.status = 'pending'
  OR NEW.id IS NOT OLD.id OR NEW.client_order_id IS NOT OLD.client_order_id
  OR NEW.fund_id IS NOT OLD.fund_id OR NEW.side IS NOT OLD.side
  OR NEW.amount_kurus IS NOT OLD.amount_kurus OR NEW.qty IS NOT OLD.qty
  OR NEW.created_ms IS NOT OLD.created_ms
BEGIN SELECT RAISE(ABORT, 'fund_order_transition'); END;
CREATE TRIGGER fund_orders_no_delete BEFORE DELETE ON fund_orders
BEGIN SELECT RAISE(ABORT, 'fund_orders_no_delete'); END;

-- Levels are earned one at a time, and only after their event is recorded.
CREATE TRIGGER level_events_in_order BEFORE INSERT ON level_events
WHEN NEW.level IS NOT (SELECT level + 1 FROM progress WHERE id = 1)
BEGIN SELECT RAISE(ABORT, 'level_order'); END;
CREATE TRIGGER progress_transition BEFORE UPDATE ON progress
WHEN NEW.id IS NOT OLD.id OR NEW.level IS NOT OLD.level + 1
  OR NOT EXISTS (SELECT 1 FROM level_events e WHERE e.level = NEW.level)
BEGIN SELECT RAISE(ABORT, 'level_transition'); END;
CREATE TRIGGER progress_no_delete BEFORE DELETE ON progress
BEGIN SELECT RAISE(ABORT, 'progress_no_delete'); END;
```

### İlerleme (şema v2, Faz 6)

v2 yalnız ekler: `level_events`, `lesson_popups` ve ilerleme tetikleyicileri. `progress`, `lesson_progress` ve `settings` tabloları v1'deki gibidir.

- **Seviye:** seviye atlanırken tek işlemde önce `level_events` satırı, sonra `progress.level + 1` yazılır. `attained_ms` şartların sağlandığı andır, uygulamanın açıldığı an değil. Unvan geri alınmaz.
- **Şartlar veritabanında değildir:** `config/levels.json`'dadır; `scripts/sync_config.py` onlardan `app/lib/config/level_rules.g.dart` dosyasını üretir. Rakam değişince kazanılmış satırlar kalır.
- **Portföy geçmişi saklanmaz:** gün kapanışları `trades`, `cash_ledger`, günlük mum ve NAV'dan yeniden kurulur.
- **Zaman:** `completed_ms` ve `seen_ms`, yazıldığı andaki `market_cursor.applied_ms`'tir; cihaz saatinden etkilenmez.
- **`settings` anahtarları** (cihazda kalır, eşitlenmez): `news_seen_ms` (Haber sekmesinde görülen en yeni haberin zamanı), `news_seen_ms:<şirket>` (aynısı hisse penceresi için), `level_shown` (penceresi gösterilen en yüksek seviye). Faz 7'nin eklediği anahtarlar aşağıdaki tablodadır. Haber işareti yoksa defterin açılışından 24 saat öncesine kadarki haberler görülmüş sayılır. Sunucuya ulaşılmadan haber işareti yazılmaz.

### `settings` anahtarları (Faz 7)

Tablo değişmez, şema v2 kalır, göç yoktur. Hepsi cihazda kalır, buluta gitmez; tek istisna `market_marker`'dır: Bölüm C'de defterin kopyasıyla birlikte ayrı bir sütun olarak gider (§10).

| Anahtar | Değer | Kural |
| --- | --- | --- |
| `market_marker` | Defterin ait olduğu piyasanın izi: kimliği alfabe sırasında en küçük üç şirketin (dosyadaki sıraya bakılmaz) ilk günlük mumu (`<kod>:<zaman>:<açılış>:<en yüksek>:<en düşük>:<kapanış>`, şirketler <code>&#124;</code> ile ayrılır) | Yakalamadan önce karşılaştırılır; tutmazsa işlem kapanır, eski deftere hiçbir şey uygulanmaz. İzi olmayan eski defter bugünkü piyasayı benimser. Yalnız izde yazılı üç şirkete bakılır: biri farklıysa piyasa başkadır; farklı olan yok ama biri dosyada yoksa bilinemez ve hiçbir şey kapanmaz. Yeni defterde ilk kayıtla aynı işlemde yazılır |
| `away_since_ms` | Uygulama arka plana geçerken `market_cursor.applied_ms` | `away_total_kurus` ile aynı işlemde yazılır. Gösterilecek özet varken, sunucuya ulaşılmamışken ya da dönüşe kadarki fiyatlar eksikken değişmez, yoksa özet görülmeden silinirdi; özet görülünce onun bittiği ana ilerler. Bildirimi gösterilmemiş bir olay varsa ondan önceki imleç yazılır |
| `away_total_kurus` | O andaki toplam değer (kuruş) | Fiyatı bilinmeyen varlık varsa yazılmaz; özette değer değişimi satırı çıkmaz |
| `away_left_ms` | Oyuncunun gerçekten çıktığı andaki `market_cursor.applied_ms` | `away_since_ms` ile aynı işlemde yazılır; bildirimi gösterilmemiş bir olay varsa ondan sonradır. Yokluk süresi bundan hesaplanır. Özet görülünce ya da özet anlatılmadan yeniden çıkılınca silinir: arada oyuncu uygulamadaydı, süre bilinmez ve pencere "Son girişinden bu yana" der. Çıkıştan sonra oyuncunun kendi hisse emri varsa da öyle sayılır ve değer değişimi satırı çıkmaz |
| `away_told` | `away_since_ms`'ten sonraki olaylardan bildirimi gösterilenler: boşlukla ayrılmış `<zaman>:dividend:<şirket>`, `<zaman>:fund:<emir>`, `<zaman>:stop:<emir>` | Bildirim görülünce eklenir, sonraki özet bunları atlar. `away_since_ms` ilerleyince ondan eski olanlar silinir. Yeni defterde ve piyasa sıfırlanınca yoktur, çünkü emir numaraları baştan başlar; Bölüm C'deki geri yükleme bütün anahtarları siler |
| `tour_done` | Turun bittiği ya da geçildiği | Yoksa ve defterde hiç işlem yoksa tur başlar. Piyasa sıfırlanınca taşınır; eski defterde işlem varsa `1` yazılır, yoksa eski oyuncuya tur yeniden başlardı |
| `guest_warned` | Misafir uyarısının gösterildiği | Uyarı ilk işlemden sonra bir kez çıkar; işlemi olan eski defterde de bir kez |
| `cloud_version` (Bölüm C) | Telefonun bildiği son bulut sürümü | Başarılı yükleme ve geri yüklemede yazılır; yoksa telefon hiç eşitlenmemiştir |
| `cloud_changed` (Bölüm C) | Son yüklemeden beri oyuncunun işi (emir, ders) olduğu | Oyuncunun işiyle aynı işlemde yazılır, yükleme o hâli kapsıyorsa silinir |

Özetin olaylarının kendisi ayrıca saklanmaz; defterden okunur (`trades.source = 'stop_loss'`, `dividend_payouts`, `stop_orders`, `fund_orders`, `level_events`).

## 5. Değişmezler ve denetim sorguları

Her değişmezin bir denetimi (A-n) vardır: A-1…A-12 ve A-14 SQL sorgusu, A-13 Dart'ta yeniden hesaplama. Sağlıklı veritabanında **hiçbiri bulgu vermez**. T-02 ve T-17 bütün A-1…A-14 denetimlerini çalıştırır; diğer testler sonunda aynı seti çalıştırır.

| # | Değişmez | Veritabanı uygulaması | Denetim |
| --- | --- | --- | --- |
| I-1 | Nakit = `SUM(amount_kurus)` = son `balance_after_kurus` | `cash_ledger_balance` | A-1 |
| I-2 | Nakit hiçbir an eksi olmaz | `CHECK (balance_after_kurus >= 0)` | A-2 |
| I-3 | `positions.qty` = Σ alım − Σ satım (araç başına, iki yönde) | `changes() = 1` (§6) | A-3 |
| I-4 | Hiçbir anda adet eksi olmaz (açığa satış yok) | `positions CHECK (qty >= 0)` | A-4 |
| I-5 | Her işlemin tam bir `buy`/`sell` satırı ve komisyon > 0 ise tam bir `commission` satırı vardır; tutarları ve zamanları işlemden gelir | `one_row_per_trade_kind`, `cash_ledger_matches_trade` | A-5 |
| I-6 | Defter, işlemler ve temettü kayıtları silinmez, değişmez | `*_no_update`, `*_no_delete` | A-6 |
| I-7 | Bir emir tek kez uygulanır | `trades.client_order_id UNIQUE` | A-7 |
| I-8 | Ödenen temettünün tam bir defter satırı vardır (tutarı ödemenin tutarı, zamanı `ex_ms`), atlananın yoktur; `qty_held`, ex anından önceki işlemlerin (`time_ms < ex_ms`) net adedidir; ters kayıt yalnız temettü satırını ve tam tutarıyla çevirir; tetiklenen zarar kesin ve gerçekleşen (`filled`) fon emrinin tam bir işlemi vardır, diğer durumdakilerin yoktur; işlem emriyle uyuşur ve `closed_ms` = işlemin `time_ms`'i | `UNIQUE(company_id, ex_ms)`, `dividend_id UNIQUE`, `stop_order_id UNIQUE`, `fund_order_id UNIQUE`, `cash_ledger_matches_dividend`, `cash_ledger_reversal`, `trades_match_fund_order`, `trades_match_stop_order` | A-8 |
| I-9 | Defterde piyasa zamanı geri gitmez | `cash_ledger_monotonic` | A-9 |
| I-10 | İlk satır tek `initial` satırıdır ve `meta.starting_cash_kurus`'a eşittir | `one_initial` + ilk açılış işlemi (§6) | A-10 |
| I-11 | İmleç vardır, geri gitmez ve hiçbir defter satırı ya da temettü kaydı (`skipped` dahil) imleçten ileride değildir | `market_cursor_monotonic`, `market_cursor_no_delete` | A-11 |
| I-12 | Bloke nakit bakiyeyi, bekleyen satış payı pozisyonu aşmaz | §6 denetimleri | A-12 |
| I-13 | `positions` satırları (adet, maliyet, tür) işlemlerden yeniden hesaplananla aynıdır | §6 adım 5 | A-13 |
| I-14 | `progress.level` = 1 + `level_events` satır sayısı; olayların seviyeleri 2'den başlar ve boşluksuzdur, `attained_ms` seviye arttıkça azalmaz (iki seviye aynı anda kazanılmış olabilir); `attained_ms`, `completed_ms` ve `seen_ms` imleçten ileride değildir | `level_events_in_order`, `progress_transition`, `*_no_update`, `*_no_delete` (sıra ve seviye); zamanlar yalnız denetimde | A-14 |

Hisse başına tek etkin zarar kes `one_active_stop` indeksiyle sağlanır.

A-12 sorguları `:commission_ppm` parametresi alır (`GameConfig.commissionPpm`).

Bir sorgu verinin kendisi yüzünden tamamlanamazsa (`SQLITE_ERROR`, örneğin toplam int64'e sığmaz) bu, o denetimin bulgusudur ve diğerleri çalışmaya devam eder. Dosyanın okunamadığını gösteren hatalar (`SQLITE_CORRUPT`, `SQLITE_IOERR`, `SQLITE_NOTADB` gibi başka her kod) bulgu sayılmaz, istisna olarak çıkar.

```sql
-- A-1 running balance
SELECT id FROM (SELECT id, balance_after_kurus,
                       SUM(amount_kurus) OVER (ORDER BY id) AS running FROM cash_ledger)
WHERE balance_after_kurus <> running;
-- A-2 negative cash
SELECT id FROM cash_ledger WHERE balance_after_kurus < 0;
-- A-3 positions vs trades (both directions)
WITH t AS (SELECT instrument_id, SUM(CASE side WHEN 'buy' THEN qty ELSE -qty END) AS q
           FROM trades GROUP BY instrument_id)
SELECT t.instrument_id FROM t LEFT JOIN positions p ON p.instrument_id = t.instrument_id
WHERE COALESCE(p.qty, 0) <> t.q
UNION
SELECT p.instrument_id FROM positions p LEFT JOIN t ON t.instrument_id = p.instrument_id
WHERE p.qty <> COALESCE(t.q, 0);
-- A-4 quantity never negative in trade order
SELECT id FROM (SELECT id, SUM(CASE side WHEN 'buy' THEN qty ELSE -qty END)
                       OVER (PARTITION BY instrument_id ORDER BY id) AS q FROM trades)
WHERE q < 0;
-- A-5 each trade has its cash rows, with its amounts and time
SELECT t.id FROM trades t
WHERE (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = t.side) <> 1
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = 'commission')
      <> (t.commission_kurus > 0)
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id)
      <> 1 + (t.commission_kurus > 0)
UNION ALL
SELECT t.id FROM cash_ledger l JOIN trades t ON t.id = l.trade_id
WHERE l.time_ms <> t.time_ms
   OR l.amount_kurus IS NOT CASE
        WHEN l.kind = 'buy'  AND t.side = 'buy'  THEN -t.gross_kurus
        WHEN l.kind = 'sell' AND t.side = 'sell' THEN  t.gross_kurus
        WHEN l.kind = 'commission'               THEN -t.commission_kurus
      END;
-- A-6 dangling references (a deleted trade or payout leaves its ledger row orphaned;
--      a deleted middle ledger row breaks A-1; tests also compare a hash of the earlier rows)
SELECT "table", rowid, parent FROM pragma_foreign_key_check;
-- A-7 duplicate orders
SELECT client_order_id FROM trades GROUP BY client_order_id HAVING COUNT(*) > 1;
-- A-8 dividends, stop orders and fund orders consistent with ledger and trades
SELECT 'payout', p.id FROM dividend_payouts p
WHERE (p.status = 'paid') <> EXISTS (SELECT 1 FROM cash_ledger l WHERE l.dividend_id = p.id)
UNION ALL
SELECT 'stop', s.id FROM stop_orders s
WHERE (s.status = 'triggered') <> EXISTS (SELECT 1 FROM trades t WHERE t.stop_order_id = s.id)
UNION ALL
SELECT 'fund', f.id FROM fund_orders f
WHERE (f.status = 'filled') <> EXISTS (SELECT 1 FROM trades t WHERE t.fund_order_id = f.id)
UNION ALL
SELECT 'stop_match', s.id FROM trades t JOIN stop_orders s ON s.id = t.stop_order_id
WHERE s.closed_ms IS NOT t.time_ms OR s.instrument_id <> t.instrument_id OR t.side <> 'sell'
   OR t.qty > s.qty OR t.price_kurus > s.trigger_price_kurus OR t.time_ms <= s.created_ms
   OR t.client_order_id <> 'stop:' || s.id
UNION ALL
SELECT 'fund_match', o.id FROM trades t JOIN fund_orders o ON o.id = t.fund_order_id
WHERE o.closed_ms IS NOT t.time_ms OR o.fund_id <> t.instrument_id OR o.side <> t.side
   OR (o.side = 'buy' AND t.gross_kurus <> o.amount_kurus) OR (o.side = 'sell' AND t.qty <> o.qty)
   OR t.time_ms <= o.created_ms OR t.client_order_id <> 'fund:' || o.id
UNION ALL
SELECT 'payout_match', p.id FROM cash_ledger l JOIN dividend_payouts p ON p.id = l.dividend_id
WHERE l.amount_kurus <> p.amount_kurus OR l.time_ms <> p.ex_ms
UNION ALL
SELECT 'reversal_match', l.id FROM cash_ledger l JOIN cash_ledger r ON r.id = l.reverses_id
WHERE r.kind <> 'dividend' OR l.amount_kurus <> -r.amount_kurus
UNION ALL
SELECT 'payout_qty', p.id FROM dividend_payouts p
WHERE p.qty_held <> (SELECT COALESCE(SUM(CASE t.side WHEN 'buy' THEN t.qty ELSE -t.qty END), 0)
                     FROM trades t WHERE t.instrument_id = p.company_id AND t.time_ms < p.ex_ms);
-- A-9 time order
SELECT id FROM (SELECT id, time_ms, LAG(time_ms) OVER (ORDER BY id) AS prev FROM cash_ledger)
WHERE time_ms < prev;
-- A-10 initial row
SELECT 1 WHERE (SELECT COUNT(*) FROM meta) <> 1
   OR (SELECT kind FROM cash_ledger ORDER BY id LIMIT 1) IS NOT 'initial'
   OR (SELECT COUNT(*) FROM cash_ledger WHERE kind = 'initial') <> 1
   OR (SELECT amount_kurus FROM cash_ledger WHERE kind = 'initial')
      IS NOT (SELECT starting_cash_kurus FROM meta);
-- A-11 the cursor exists and is not behind the ledger or a payout (skipped ones included)
SELECT 1 WHERE (SELECT COUNT(*) FROM market_cursor) <> 1
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(time_ms) FROM cash_ledger)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(ex_ms) FROM dividend_payouts);
-- A-12 pending fund orders are covered by cash and by held units
SELECT 'cash' WHERE
  (SELECT COALESCE(SUM(amount_kurus + (amount_kurus * :commission_ppm + 500000) / 1000000), 0)
   FROM fund_orders WHERE status = 'pending' AND side = 'buy')
  > COALESCE((SELECT balance_after_kurus FROM cash_ledger ORDER BY id DESC LIMIT 1), 0)
UNION ALL
SELECT o.fund_id FROM fund_orders o LEFT JOIN positions p ON p.instrument_id = o.fund_id
WHERE o.status = 'pending' AND o.side = 'sell'
GROUP BY o.fund_id HAVING SUM(o.qty) > COALESCE(MAX(p.qty), 0);
-- A-14 the level follows its events; no progress is ahead of the cursor
SELECT 'level' WHERE (SELECT level FROM progress) IS NOT 1 + (SELECT COUNT(*) FROM level_events)
UNION ALL
SELECT 'event' FROM (SELECT level, attained_ms, ROW_NUMBER() OVER (ORDER BY level) AS n,
                            LAG(attained_ms) OVER (ORDER BY level) AS prev FROM level_events)
WHERE level <> n + 1 OR attained_ms < prev
UNION ALL
SELECT 'time' WHERE (SELECT applied_ms FROM market_cursor) < (SELECT MAX(attained_ms) FROM level_events)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(completed_ms) FROM lesson_progress)
   OR (SELECT applied_ms FROM market_cursor) < (SELECT MAX(seen_ms) FROM lesson_popups);
```

**A-13 (Dart, `audit.dart`):** SQL'de yuvarlama tekrarlanmaz; denetim `trades`'i `id` sırasıyla yeniden oynatır. Alış: adet `+qty`, maliyet `+gross + commission`. Satış: düşen maliyet §2'deki `removed_cost` (aynı `half_up` işlevi), adet `−qty`. Sonuç her araç için `positions` satırıyla (`qty`, `cost_basis_kurus`, `instrument_kind`) aynı olmalıdır. Bulgu sayılır: işlemi olan aracın satırı yoksa, işlemi olmayan aracın satırında adet ya da maliyet 0 değilse, ya da aynı aracın işlemlerinde tür karışıksa.

## 6. İşlem sınırları (transaction)

Her işlem drift `transaction(() async { … })` ile yazılır; drift yalnızca kendi `transaction()` çağrılarını sıraya koyar, bu yüzden elle `BEGIN` yazılmaz (aradaki başka sorgular işleme karışabilir). drift 2.34'ten beri SQLite işlemini `BEGIN IMMEDIATE` ile açar. İşlev içinde istisna → drift `ROLLBACK` yapar, veritabanı değişmez.

**Red, istisna değil sonuç değeridir** (`TradeError`): reddedilen emir hiçbir satır yazmaz, ama aynı işlem içinde daha önce uygulanmış piyasa olayları ve imleç kalır. Emrin satırları yazılmaya başladıktan sonraki her hata istisnadır ve her şeyi geri alır.

**SQLite hataları** işlemi her zaman tümüyle geri alır (imleç ve olaylar dahil). Cihazın dosyaya yazamadığını gösteren kodlar (`SQLITE_BUSY`, `SQLITE_READONLY`, `SQLITE_IOERR`, `SQLITE_FULL`, `SQLITE_CANTOPEN`) geri almadan sonra çağırana `storage` reddi olarak döner; aynı `client_order_id` ile yeniden denemek güvenlidir. Diğer kodlar istisna olarak çıkar: kısıt ya da tetikleyici hatası (`SQLITE_CONSTRAINT`) programlama hatasıdır, kullanıcı hatası gibi gösterilmez; bozuk dosya (`SQLITE_CORRUPT`, `SQLITE_NOTADB`) yeniden denemeyle düzelmez, `ledgerDamaged` olarak gösterilir (§8 > Yeniden başlama).

**İlk açılış:** `meta` satırı yoksa, veri yerleştikten ve sunucu saati eşitlendikten sonra tek işlemde çalışır: `INSERT meta` → `INSERT cash_ledger (initial, +starting_cash_kurus)` → `INSERT market_cursor` → `INSERT progress (level 1)`. `meta.created_ms`, `initial` satırının `time_ms`'i ve `applied_ms` aynı piyasa anıdır: o anda eldeki veride yayımlanmış, `now`'ı geçmeyen son tick. Veri yoksa ilk açılış bekler. Yarım kalırsa hiçbiri yoktur ve sonraki açılış yeniden dener.

**Ortak başlangıç (bütün emir ve iptaller).** Hisse AL/SAT, zarar kes, fon emri, `cancelStop` ve `cancelFundOrder` tek bir `transaction` içinde, önce şu adımları bu sırayla çalıştırır:

- a. Aynı `client_order_id` varsa hiçbir şey yazılmaz, var olan işlem ya da emir sonuç olarak döner (hata değil); diğer parametreler farklı olsa da böyledir. İptallerde bu adım yoktur.
- b. `now < applied_ms` → `clockBehind`.
- c. `now`'ı kapsayan tick yoksa → `noPrice` (veri bitince işlem kapalıdır, FR-17). Tick imleçten gerideyse (yalnız tick ızgarası değişmiş veride olabilir) → `clockBehind`.
- d. Bekleyen olaylar bu tick anına kadar uygulanır ve imleç yazılır (§7).
- e. Uygulanamayan olay kaldıysa → `eventsPending`.

İptaller de **bilerek** bu hatalarla reddedilir: görülmemiş veride tetiklenmiş olabilecek bir zarar kesi ya da gerçekleşmiş olabilecek bir fon emrini kimse iptal edemez. Kullanıcı eyleminin `created_ms` ve `closed_ms` değeri `now`'dır. Sonra akışın kendi adımları gelir.

**Hisse AL / SAT:** emir kimliği (`client_order_id`, UUID v4) onay penceresi açılırken üretilir; çift dokunuş aynı kimliği gönderir.

1. Şirketin o tick'te fiyatı yoksa ya da 0 ise → `noPrice`. `qty ≤ 0` → `invalidQty`. SAT: `qty > positions.qty` ya da satır yoksa → `insufficientQty`.
2. `gross_kurus`, `commission_kurus` hesaplanır (§2); sığmazsa `overflow`. AL: `bakiye − bloke < gross + commission` → `insufficientCash` (FR-04). Yeni bakiye, adet ya da maliyet int64'e sığmayacaksa `overflow`.
3. `INSERT INTO trades …` (`time_ms` = tick anı).
4. `INSERT INTO cash_ledger` AL: `buy −gross`, sonra `commission −commission_kurus` (yalnızca > 0); SAT: `sell +gross`, sonra `commission`. `balance_after_kurus` bir önceki satırdan hesaplanır; tutarı tetikleyici yeniden denetler.
5. Pozisyon: AL `INSERT … ON CONFLICT(instrument_id) DO UPDATE SET qty = qty + ?, cost_basis_kurus = cost_basis_kurus + gross + commission`; SAT `UPDATE positions SET qty = qty − ?, cost_basis_kurus = cost_basis_kurus − removed_cost WHERE instrument_id = ? AND qty >= ?`. SAT'ta `changes()` tam 1 değilse istisna.
6. SAT sonrası adet 0 ise o hissenin etkin zarar kes emri aynı işlemde `cancelled` olur (`closed_ms = now`). Kısmi satışta emir kalır.

Satış komisyonu brütü aşamaz (oran `< 1` olduğundan); satış nakdi eksiye düşüremez.

**Zarar kes emri** (hisse başına tek etkin emir): `progress.level` 2'den küçükse → `levelLocked`; hissenin o tick'te fiyatı yoksa ya da 0 ise → `noPrice`; `qty ≤ 0` ya da tetik `≤ 0` → `invalidQty`; `qty > positions.qty` → `insufficientQty`; etkin emir varsa → `stopExists`; tetik güncel fiyattan düşük değilse → `triggerNotBelowPrice`. `INSERT stop_orders (active, created_ms = now)`.

**Fon emri** (ADR-0011): AL'da fon sektör fonuysa ve `progress.level` 2'den küçükse → `levelLocked`; fonun `now`'da bilinen NAV'ı yoksa ya da 0 ise → `noPrice` (yoksa emir sonsuza kadar bekleyebilir); `amount_kurus ≤ 0` (AL) ya da `qty ≤ 0` (SAT) → `invalidQty`. AL: `amount_kurus + komisyon ≤ bakiye − bloke`, değilse `insufficientCash`; tutar bilinen son NAV'da 0 paya düşüyorsa `amountTooSmall`. SAT: `qty ≤ positions.qty − bekleyen satış payı`, değilse `insufficientQty`; bilinen son NAV'da brüt 0 ise `amountTooSmall`. `INSERT fund_orders (pending, created_ms = now)`. Nakit ve pozisyon NAV gelene kadar değişmez.

**İptal** (zarar kes ve fon emri): emir hâlâ açıksa `status = 'cancelled'`, `closed_ms = now`; değilse (hiç olmayan emir kimliğinde de) `alreadyClosed` (adım d'de gerçekleşen olay da yazılmış kalır).

**Seviye kilidi** yalnız bu iki yeni emri tutar. Satış, iptal, bekleyen fon emrinin gerçekleşmesi ve zarar kesin tetiklenmesi seviyeye bakmaz; evrende olmayan fon kilitli sayılmaz. Önceki sürümden gelen etkin zarar kes ve sektör fonu bu yüzden 1. seviyede de çalışır.

**Seviye değerlendirmesi** (`ProgressStore.evaluate`): tek transaction; bütün `trades` ve `cash_ledger` satırlarından gün kapanışlarını kurar, şartlar sağlandıkça `level_events` ve `progress` yazar (uzun yokluktan sonra iki seviye olabilir). Yalnız imlecin geçtiği kapanışlar sayılır: imleç tam kapanıştayken aynı tick'teki işlem o günü hâlâ değiştirebilir. `attained_ms` = şartların sağlandığı an ile bir alt seviyenin `attained_ms`'inden geç olanı. `AccountController` onu yakalama ve emirlerle aynı kuyrukta, ayrı bir iş olarak çalıştırır (bekleyen emirler önce geçer): uygulama açılınca, yeni bir piyasa günü kapanınca, yeni piyasa verisi inince ve ders tamamlanınca; her tick'te değil. Hatası işlemi kapatmaz.

**Ders, pop-up ve görüldü işaretleri** defter açıksa yazılır; `clockBehind` ve `dataEnded` engellemez. Aynı ders ya da pop-up ikinci kez yazılmaz, ilk zaman kalır. `settings`'teki değerler geri gitmez.

## 7. Piyasa olayları (zarar kes, temettü, fon emri)

Uygulama açılışında, her yeni tick'te ve bütün emir ve iptal işlemlerinin başında (§6 adım d) aynı yordam çalışır. Bütün yakalama **tek transaction**'dır (emirlerde emrin transaction'ı içindedir).

1. Olay aralığı `(applied_ms, hedef]`; hedef = `now`'ı ve yayımlanmış son tick'i geçmeyen son tick. `hedef ≤ applied_ms` ise hiçbir şey yapılmaz.
2. Aday olaylar:
   - **Temettü:** `ex_ms` aralıkta olan ve o anda elde hisse bulunan şirketler. Hak adedi `trades.time_ms < ex_ms` olan işlemlerden hesaplanır (FR-07; ex tick'inde alınan hisse hak kazanmaz).
   - **Fon emri:** her `pending` emir için `day_ms > created_ms` olan ilk NAV, `day_ms` aralıktaysa. (Tam NAV anında verilen emir ertesi günü bekler.) İmleç geçtikten sonra yayımlanan bir NAV'a geriye dönük işlem yazılamaz: emir `applied_ms`'ten sonraki ilk NAV'dan gerçekleşir, sonsuza kadar beklemez. `funds.json` kırpılmaz, bu yüzden uzun kapalılıkta NAV eksilmez. NAV eksiği imleci tutmaz (atlanır), fiyat eksiği tutar (madde 7): motor NAV'ı tick'lerle aynı imzalı dosya kümesinde yazar, bu yüzden tick'i olan bir anın NAV'ı da vardır; yine de eksikse emir kaybolmaz, yalnız sonraki NAV'ı alır. Atlanan bir fiyat ise zarar kesi sessizce kaçırırdı.
   - **Zarar kes:** her `active` emir için aralıktaki ilk tetik (FR-05): tick fiyatı `≤ trigger_price_kurus` ve tick anı `> created_ms`; satış fiyatı o tick'in fiyatı. Tick'in kapsamadığı geçmiş için mum yedeği (aşağıda).
3. Her olayın anahtarı `(time_ms, tür, kimlik)`'tir; tür sırası temettü < fon emri < zarar kes, kimlik temettüde `company_id`, emirlerde emir `id`'si. Döngü her adımda son işlenen anahtardan büyük en küçük olayı seçip uygular; başlangıç "imleçten sonraki her şey"dir (`time_ms > applied_ms`). Kalıcı imleç döngü sırasında değişmez, sonda bir kez yazılır. Böylece aynı milisaniyedeki olayların hepsi uygulanır, hiçbiri iki kez uygulanmaz. Her olay bir sonrakinin durumunu belirler.
4. **Temettü:** `INSERT INTO dividend_payouts (…) ON CONFLICT DO NOTHING RETURNING id`. Satır dönmezse olay zaten işlenmiştir. `amount_per_share_kurus = 0` ise `status = 'skipped'`, defter satırı yazılmaz; değilse `status = 'paid'` ve `cash_ledger dividend` satırı (`time_ms = ex_ms`).
5. **Fon emri:** `qty` ve `gross_kurus` §2'den. NAV, pay ya da brüt 0 ise (ya da beklenmedik biçimde nakit veya pay yetmiyorsa) `status = 'void'`, `closed_ms = day_ms`; bloke çözülür. Değilse `INSERT INTO trades … ON CONFLICT DO NOTHING RETURNING id` (`client_order_id = 'fund:<id>'`, `time_ms = day_ms`, `source = 'user'`, `fund_order_id = id`), sonra §6 adım 4-5, `status = 'filled'`, `closed_ms = day_ms`.
6. **Zarar kes:** satılan adet = `min(stop.qty, o andaki qty)`; adet ya da fiyat 0 ise `status = 'void'`, `closed_ms` = olay anı. Değilse `INSERT INTO trades … ON CONFLICT DO NOTHING RETURNING id` (`client_order_id = 'stop:<id>'`, `source = 'stop_loss'`, `stop_order_id = id`), sonra §6 adım 4-5 (adım 6 uygulanmaz: pozisyon sıfırlansa da bu emir `cancelled` değil `triggered` olur), `status = 'triggered'`, `closed_ms` = olay anı.
7. **İmleç:** `applied_ms = hedef`. Etkin bir zarar kesin fiyatı ne tick'te ne mum yedeğinde bulunabilen bir boşluk varsa hedef boşluktan önceki son ana çekilir: o ana kadarki olaylar uygulanır, imleç boşluğu geçmez, bütün emir ve iptaller `eventsPending` ile reddedilir ("veri bekleniyor"), veri inince yeniden denenir. Kodda `coveredUntilMs`: döngü bitince, kalan etkin emirlere göre hesaplanır (boşluktan önce tetiklenen emir artık fiyat istemez). Boşluğun gerisindeki temettü ve fon emri de bekler. Son tick'i hedeften sonra olan mum (ya da bilinmeyen dilim) da boşluk sayılır: düşük gelecekte olabilir, hedef ondan önceki son tick'e çekilir; bir hissenin boşluğu başka bir hissenin mumunu bölüyorsa hedef o mumun da öncesine çekilir.

**İmlecin yazılma sıklığı:** olay uygulanan yakalama ve emir/iptal işlemi imleci her zaman aynı transaction'da yazar. Olaysız arka plan yakalamasında imleç tembel yazılabilir: dakikada en çok bir kez ve uygulama arka plana geçerken.

**Saat (`AccountController`):** deftere, ilk yenileme denemesi bitmeden (`MarketController.settled`) ve hiç sunucu saati görülmeden dokunulmaz. Deneme başarısızsa (internetsiz açılış) önceki çalışmadan kalan saat farkı kullanılır. Cihaz saati bu arada ileri alınmışsa imleç gerçek zamanı geçebilir, ama yayımlanmış son tick'i geçemez; saat düzelince gerçek zaman imlece yetişene kadar işlem `clockBehind` ile kapalıdır (`Date` başlığı saniyelik olduğundan 1 sn'den kısa gerilik ekranda gösterilmez; defterin denetimi kesindir).

**Arka plandan dönüş:** uygulama arka plana geçerken imleç o anın saatiyle yazılır; dönüşten sonra başlayan yenileme bitene kadar (başarılı ya da başarısız) olay uygulanmaz, emir alınmaz (`loading`). Cihaz saati arada değişmiş olabilir ve ileri bir saatle satılan zarar kes geri alınamaz. Arka plana geçmeden önce ya da arka plandayken başlamış yenileme sayılmaz, ardından yenisi beklenir. Düzenli yenileme ve arka plana geçmeyen kısa odak kayıpları işlemi kapatmaz. Yenileme başarısızsa önceki saat farkıyla sürülür.

**Hata:** açık bir emrin işleminde `RETURNING` satır dönmezse bu iç hatadır: istisna fırlatılır, bütün transaction geri alınır. Yakalama içinde taşma ya da başka bir istisna da aynıdır: hiçbir olay ve imleç yazılmaz, hesap durumu `storageError` olur (işlem kapalı, piyasa ekranları çalışır), hiçbir şey silinmez ve sıfırlanmaz. Emirden bağımsız yakalamada (`catchUp`) red değeri yoktur: SQLite hataları da istisna olarak çıkar; yeniden denenebilir olanları (§6'daki dosyaya yazamama kodları) `isLedgerStorageFailure` ayırır. Bunlar her tick'te, diğer hatalar yalnız uygulama öne gelince, yeni piyasa verisi inince ya da elle yeniden denenir.

**Mum yedeği:** her an için o anı kapsayan en ince kaynak kullanılır: tick (son 2 gün), 1 sa mum (31 gün), 1 gün mum (tümü). Başından okunan bir piyasa gününün tamamı tick ve 1 sa mumda yoksa (1 sa mumların başladığı gün yarımdır) o gün günlük mumdan okunur; böylece kaynaklar arasında boşluk ve çakışma olmaz. İmleç ya da emir günün içindeyse kalan saatler tick ve 1 sa mumdan okunur; aradaki yalnız günlük mumun kapsadığı saatler bilinmeyen dilimdir: olay üretmez, tarama o gün içindeki bir sonraki ince kaynaktan sürer. Günün kalanında ince kaynak hiç yoksa günlük mumun kapanışına bakılır. Günlük mum da yoksa boşluktur. 1 dk mum kullanılmaz.

- Kovanın son tick'i: `t_ms + süre − 10 sn` (1 sa: `t_ms + 3 590 000`, 1 gün: `t_ms + 86 390 000`; 10 sn `manifest.tick_seconds`'tır).
- Tetik: `low ≤ tetik` olan ilk kova. Fiyat: `min(open, tetik, close)`. Olay anı: kovanın son tick'i. Kapanış, mum içindeki sıçrama tetiğin altında kaldıysa tetik fiyatı verilmesin diye eklendi; böylece kapalı durmak ortalamada tick'ten iyi fiyat vermez. Önceden kaydedilmiş satışlar değişmez; denetim (A-8) yalnız `fiyat ≤ tetik` ister, eski fiyatları da kabul eder.
- Kova, son tick'i olay aralığında ve `created_ms`'ten sonraysa adaydır; satış fiyatı böylece her zaman `≤ tetik` ve anı `> created_ms` olur (`trades_match_stop_order`).
- İmlecin (`applied_ms`) ya da emrin verildiği anın içinde kaldığı kovada düşük, o andan önce olmuş olabilir: yalnız `close ≤ tetik` ise tetiklenir, fiyat `close`.

**Bölünmüş yakalama:** aynı dosyalarla bir aralığı tek seferde ya da iki adımda işlemek aynı olayları verir. Fark yalnız dosyalar arada değişirse olabilir: ilk ziyarette tick'te olan fiyat ikincide yalnız mumdaysa. İmleçten (ya da emirden) sonraki bir düşük şu iki yerde görülmez: içinde kalınan saatlik mumda, kapanış tetiğin üstündeyse; içinde kalınan günün yalnız günlük mumun kapsadığı saatlerinde, ardından ince kaynak geliyorsa ya da gün kapanışı tetiğin üstündeyse. Veri inceliği bunları ayırt etmeye yetmez; aynı günün tick ya da tam 1 sa mumla kapsanan saatlerinde ve sonraki günlerde hiçbir düşük kaçmaz.

Tekrar çalışma güvenlidir: imleç uygulanmış olayları aralığın dışında bırakır, kapanmış emir aday olmaz (kapalı emre ikinci işlem `trade_order_mismatch` ile reddedilir), yinelenen temettü `ON CONFLICT DO NOTHING` ile atlanır. Temettü dosyada 400 gün durur; daha uzun kapalılıkta kaçan temettü bulunamaz.

## 8. Şema göçleri

- drift `schemaVersion` = `PRAGMA user_version`; `meta.schema_version` aynı değeri taşır, açılışta karşılaştırılır (uyuşmazlık → `LedgerVersionMismatch`: yazma yok, hata ekranı). İlk sürüm 1'dir.
- Göç `MigrationStrategy.onUpgrade` + `stepByStep`, sürüm başına bir adım, tek işlem içinde. `meta.schema_version` ve `user_version` aynı işlemde yazılır.
- **Göç öncesi yedek:** yalnız dosyanın sürümü uygulamanınkinden eskiyse, hiçbir şey değişmeden önce, `VACUUM INTO` ile aynı özel klasöre `ledger.sqlite.backup-v<eski sürüm>` yazılır (dosya adı veritabanınınkinden türer). Önce `.tmp` adıyla yazılır, `user_version` ve `quick_check` ile denetlenir, diske boşaltılır, sonra adı değiştirilir; bu yüzden sağlam bir yedeğin yerine yarım ya da bozuk bir kopya geçmez. Yedek alınamazsa (disk dolu gibi) göç başlamaz ve dosya eski sürümde kalır. Yedekler yalnız başarılı bir açılıştan ve temiz bir denetimden sonra silinir. Defter dosyası yokken duran yedek kayıp bir defterindir: yeni defter oluşturulmadan önce adı `ledger.sqlite.lost-v<sürüm>` olur (varsa `-2`, `-3`…; eskisinin üzerine yazılmaz) ve hiçbir açılış onu silmez. Adı değiştirilemezse yeni defter oluşturulmaz.
- **v1 → v2 (Faz 6):** §4'teki `level_events`, `lesson_popups` ve ilerleme tetikleyicileri eklenir; var olan satırlara dokunulmaz (`meta.schema_version` dışında) ve satır eklenmez. v1 `progress` satırını (1, 1) defter oluşturulurken yazar ve bir daha değiştirmez, `lesson_progress`'e hiç yazmaz; bu yüzden göçten sonra seviye 1, `level_events` boştur ve A-14 temizdir.
- **Göç sonrası denetim:** açılışta tamamlanmış bir yedek duruyorsa `runAudit` çalışır; yalnız bulgu yoksa yedek silinir. Denetim uzun defterde saniyeler sürebildiğinden açılışı ve işlemi bekletmez: açılış dönmeden defterin o anki hâli belleğe kopyalanır, denetim ayrı bir isolate'te bu kopyada çalışır (`LedgerDatabase.openAudit`). Bu yüzden açılıştan sonraki işlemler o açılışın sonucunu ne gizler ne bozar, defterin arada kapanması da denetimi etkilemez. Bulgu varsa ya da denetim çalışamıyorsa defter açık ve işlem serbest kalır, yedek durur, sonraki açılışlar o günkü hâli yeniden denetler; `AccountController` bunu uygulama açılışı başına bir kez cihaz günlüğüne yazar: yalnız denetim kodları (`LedgerAuditFindings([A-13])`) ya da `ledgerErrorForLog`'dan geçmiş hata; tutar ve kimlik yazılmaz. Uygulama denetim bitmeden kapanırsa yedek kalır ve sonraki açılış denetler. Sınır: yedek kaldıysa ya da uygulama denetim bitmeden kapandıysa sonraki açılış o günkü hâli denetler; arada yapılan işlemler (örneğin maliyeti yanlış bir pozisyonun tamamını satmak) bulguyu gizleyebilir ve yedek o zaman silinir.
- Her sürümün şeması `drift_dev schema dump` ile `app/drift_schemas/` altına konur; `drift_dev schema generate` bunlardan test yardımcılarını (`app/test/generated/ledger_schemas/`) üretir, `drift_dev schema steps` ise göç adımlarının şema tanımlarını (`app/lib/data/ledger/ledger_steps.dart`). CI üçünün güncel olduğunu denetler; eski sürümlerin dökümü değişmez. `app/test/fixtures/ledger_v1.sqlite` Faz 5 uygulamasının yazdığı gerçek bir v1 dosyasıdır. Her göç için `SchemaVerifier` testi: eski sürüm + örnek veri → yeni sürüm, şema eşleşir ve A-1…A-14 boş döner.
- Göç asla satır silmez; `cash_ledger`, `trades`, `dividend_payouts` satırları göçten önce ve sonra aynıdır (T-16).
- Cihazda daha yeni bir şema varsa (eski uygulama sürümü) veritabanı açılmaz (`LedgerTooNew`), güncelleme istenir.
- Açılamayan veritabanı **silinmez ve sıfırlanmaz**.
- **Yeniden başlama:** yalnız bozuk defterde (`isLedgerDamaged`: `SQLITE_CORRUPT`, `SQLITE_NOTADB`, `LedgerVersionMismatch`) ve oyuncu ikinci kez onaylayınca. Hasarı ders ya da seviye kaydı da ortaya çıkarabilir; bulununca, dosya yeniden açılabilse de yeniden başlayana ya da uygulama kapanana kadar hatırlanır. Hata tek seferlik ve yanlış olabilir; bu yüzden onaydan sonra defter önce yeniden açılıp denetlenir (`PRAGMA integrity_check` ve `runAudit`). İkisi de temizse defter kalır, oyuncu kaldığı yerden devam eder; hasar bulunursa aşağıdaki gibi taşınır. Telefon o an dosyayı okuyamıyor ya da yazamıyorsa (disk dolu, G/Ç hatası, meşgul) bu defter hakkında bir şey söylemez: hiçbir şey taşınmaz, oyuncu sonra yeniden dener. `AccountController.startOver` bağlantıyı kapatır, `archiveLedger` dosyayı yanındaki `ledger-damaged-<n>` klasörüne taşır, sonra ilk açılıştaki gibi yeni defter kurulur. Önce `-shm`, `-wal` ve `-journal`, en son asıl dosya taşınır: yarıda kalırsa asıl dosya yerindedir, sonraki deneme aynı klasörde tamamlar ve yeni defterin yanında eski günlük kalmaz. Klasördeki hiçbir dosyanın üzerine yazılmaz.
- **Yeni piyasa:** `market_marker` tutmuyorsa (`marketReset`) hesap, hareketler ve bekleyen özet gösterilmez, eski deftere piyasadan hiçbir şey uygulanmaz ve seviye değerlendirilmez; ders tamamlanabilir. Oyuncu onaylayınca `AccountController.startInNewMarket` şu sırayla çalışır:
  1. Taşınacaklar `ledger-carry.json` dosyasına yazılır (önce `.tmp`, sonra ad değişir): seviye, biten dersler, görülen pop-up'lar, `level_shown`, `tour_done`, `guest_warned`. Para, hisse, emir, haber ve ayrılma işaretleri taşınmaz.
  2. `PRAGMA wal_checkpoint(TRUNCATE)` günlüğün tamamını asıl dosyaya geçirir; `busy` dönerse durulur. Bağlantı kapanır.
  3. Defter `ledger-market-<n>` klasörüne taşınır. Bozuk olmayan bir defterin yanında dolu bir `-wal` ya da `-journal` varsa `archiveLedger` reddeder: günlük önce taşınıp uygulama ölseydi, defter son işlemleri olmadan sorunsuzmuş gibi açılırdı.
  4. Yeni defterin ilk kaydı, izi ve taşınanlar **tek işlemde** yazılır; `attained_ms`, `completed_ms` ve `seen_ms` yeni imleçtir. Yeni piyasanın ilk tick'i henüz yoksa bu, sonraki bir açılışta olabilir.
  5. `ledger-carry.json` silinir. Defter açıldığında ilk kaydı varsa da silinir: yarıda kalmış bir geçişten kalmıştır.

  Uygulama hangi adımda ölürse ölsün ya eski defter tam ve yerindedir (pencere yeniden gelir) ya da yeni defter taşınanlarla kurulur. Dosyanın içeriği bozuksa hata günlüğe yazılır ve oyuncu 1. seviyeden başlar; eski defter klasörde durur. Dosya okunamıyorsa sonraki üç denemede yeniden okunur, yine olmazsa aynı yol izlenir; oyuncu dışarıda kalmaz.
- **Taşınan defterin klasörü** nedeni söyler (Faz 7): bozuk defter `ledger-damaged-<n>`, sıfırlanan piyasanın defteri `ledger-market-<n>`, hesaptaki kopya seçilince telefondaki `ledger-replaced-<n>` (Bölüm C).

## 9. Defter test listesi

Konum `app/test/data/`. `docs/test-stratejisi.md` bu listeye bağlantı verir, tekrar yazmaz. Her test sonunda A-1…A-14 çalışır.

| # | Test | Beklenen |
| --- | --- | --- |
| T-01 | `trade_exception_mid_transaction_rolls_back` | Defter adımından (§6 hisse adım 4) sonra hata fırlatılır; `trades`, `cash_ledger`, `positions`, `market_cursor` değişmez |
| T-02 | `killed_process_mid_trade_keeps_invariants` | Ayrı süreç döngüde işlem yazarken 20 ayrı anda öldürülür (SIGKILL; Windows'ta `TerminateProcess`); yeniden açılışta A-1…A-14 boş, onaylanmış her işlem yerinde, son işlem ya tam vardır ya yoktur, defter yeni işlem kabul eder. Süreç çökmesini kanıtlar; elektrik kesintisini değil |
| T-03 | `buy_writes_trade_ledger_position_consistently` | FR-04 örneği: 100.000,00 TL, 10 × 42,10 → nakit 9.957.858 kuruş, adet 10, maliyet 42.142 |
| T-04 | `duplicate_client_order_id_applies_once` | Aynı kimlikle iki gönderim → tek `trades` satırı, ikinci çağrı ilk işlemi döner |
| T-05 | `commission_rounding_boundaries` | brüt 42.500 → 43 (0,425 → 0,43); 42.400 → 42 (0,424 → 0,42); 500 → 1; 499 → 0; 1 → 0 |
| T-06 | `fund_units_floor_and_zero_rejected` | 100,00 TL @ `nav_e4` 30.000 → 33.333.333 mikro-pay; 0 paya düşen tutar reddedilir |
| T-07 | `insufficient_cash_rejected` | Kullanılabilir nakit (bakiye − bloke) < brüt + komisyon → `insufficientCash`, satır yazılmaz; doğrudan SQL ile eksi bakiye `CHECK` ile reddedilir |
| T-08 | `oversell_rejected` | Eldekinden fazla SAT ya da bekleyen satıştaki payı yeniden satma → `insufficientQty`; `changes() = 0` → `ROLLBACK`; doğrudan SQL ile `qty < 0` reddedilir |
| T-09 | `retroactive_stop_loss_applied_once` | Kapalıyken tetik; yordam iki kez → tek satış, tetik tick'inin fiyatından, `status = 'triggered'` |
| T-10 | `dividend_applied_once_with_qty_at_ex` | Yordam iki kez → tek ödeme; ex anında alınan hisse hak kazanmaz |
| T-11 | `append_only_tables_reject_update_delete` | `cash_ledger`, `trades`, `dividend_payouts` üzerinde `UPDATE`/`DELETE` ve `INSERT OR REPLACE` → `*_append_only`. Defterde `REPLACE` önce `BEFORE INSERT` tetikleyicilerine takılır: bakiyeyi sürdürmeyen satır `ledger_balance_mismatch`, sürdüren satır `ledger_append_only` ile reddedilir |
| T-12 | `events_applied_in_time_order` | Zarar kes ex'ten önce tetiklenirse temettü ödenmez, sonra ise ödenir; geri giden zaman `ledger_time_backwards` |
| T-13 | `ledger_rows_must_match_source` | Yanlış `balance_after_kurus` → `ledger_balance_mismatch`; işlemle uyuşmayan tutar/zaman → `ledger_trade_mismatch`; temettüyle uyuşmayan → `ledger_dividend_mismatch`; `initial`, `buy`, `sell` ya da `commission` satırının tersi → `reversal_mismatch`; emriyle uyuşmayan ya da kapalı emre yazılan işlem (araç, yön, tutar/adet, fiyat > tetik, zaman ≤ `created_ms`, yanlış kimlik) → `trade_order_mismatch` |
| T-14 | `fund_round_trip_never_gains` | Sabit tohumlu tutar ve NAV: aynı NAV'da al-sat geliri ≤ ödenen tutar |
| T-15 | `overflow_uses_bigint_or_rejects` | Çok büyük pay × NAV doğru hesaplanır ya da reddedilir, sessiz taşma yok |
| T-16 | `migration_vN_to_vN+1_preserves_ledger` | Her göç için; `SchemaVerifier` + değişmez tablolar aynı |
| T-17 | `random_operation_sequences_keep_invariants` | Tohumlu rastgele AL/SAT/zarar kes/fon/temettü/hata dizileri (≥ 1.000 adım); her adımdan sonra A-1…A-14 boş |
| T-18 | `order_transition_rules` | Kapanmış zarar kes ya da fon emri değişmez ve silinmez (`INSERT OR REPLACE` dahil); tetik fiyatı, tutar ve pay değiştirilemez |
| T-19 | `rounding_vectors_match_adr_0005` | Ortak test vektörleri Dart ve Python'da aynı sonucu verir (ADR-0005) |
| T-20 | `zero_dividend_skipped_once` | `amount_per_share_kurus = 0` → `skipped` satırı, defter satırı yok; yordam iki kez → tek satır |
| T-21 | `trade_rejected_while_event_unapplied` | Etkin zarar keste fiyat boşluğu → hisse AL/SAT, zarar kes, fon emri ve iki iptal `eventsPending`; emir yazılmaz, imleç boşluğu geçmez; veri gelince olay sonra işlem uygulanır |
| T-22 | `first_run_is_atomic` | İlk açılış işleminin ortasında hata → `meta`, `cash_ledger`, `market_cursor` boş; yeniden açılış hepsini birlikte yazar |
| T-23 | `cursor_never_moves_back` | Geri giden, silinen ya da `REPLACE` edilen imleç reddedilir; `now < applied_ms` → hisse AL/SAT, zarar kes, fon emri ve iki iptal `clockBehind`, satır yazılmaz |
| T-24 | `fund_order_fills_at_next_nav` | NAV'dan 1 sn önce verilen emir o NAV'dan, tam NAV anında verilen ertesi günden; o zamana kadar nakit değişmez, tutar bloke; gerçekleşen emir iptal edilemez |
| T-25 | `full_sale_cancels_stop` | Tamamı satılan hissenin emri `cancelled`; yeniden alınan hisseyi satmaz; ikinci etkin emir reddedilir |
| T-26 | `stop_candle_fallback` | Tick'in kapsamadığı düşüş saatlik ya da günlük mumdan bulunur; emirden önceki düşük tetiklemez |
| T-27 | `newer_schema_is_not_opened` | Daha yeni `user_version` → `LedgerTooNew`, dosyanın içeriği değişmez (geride kalmış WAL kapanışta dosyaya işlenir, satır kaybolmaz) |
| T-28 | `non_integer_values_rejected` | `INTEGER` sütuna `0.5` ya da `'abc'` yazmak (`STRICT`) reddedilir |
| T-29 | `replay_audit_catches_wrong_cost` | Maliyeti ya da türü bozulmuş pozisyon A-13 bulgusu verir |
| T-30 | `same_instant_events_all_applied_once` | Aynı `ex_ms`'te iki temettü ve aynı anda fon gerçekleşmesi → üçü de uygulanır, yordam yeniden çalışınca hiçbiri yinelenmez |
| T-31 | `v1 to v2` | Faz 5 uygulamasının yazdığı v1 dosyası (işlemler, etkin ve tetiklenmiş zarar kes, bekleyen fon emirleri, temettü) göç eder: her v1 satırı aynı, iki sürüm numarası 2, seviye 1, şema yeni defterinkiyle aynı, denetimler boş |
| T-32 | `v1 to v2` | Göçün her ifadesinde sırayla hata → dosya v1 kalır, içerik ve yedek aynı; sonraki açılış göçü tamamlar. Commit'ten önce öldürülen uygulamanın dosyası da v1'dir |
| T-33 | `v1 to v2` | Göçten sonra denetim bulgu verirse ya da çalışamazsa yedek kalır (sonraki açılışlarda da) ve yalnız kodlar bir kez günlüğe yazılır; temizse silinir. Açılış ve yazma denetimi beklemez; denetim açılıştaki hâli görür |
| T-34 | `level_rules` | Sırasız olay → `level_order`; olaysız, geri giden ya da atlayan seviye → `level_transition`; seviye, ders ve pop-up satırlarında güncelleme, silme ve `INSERT OR REPLACE` reddedilir |
| T-35 | `progress_test` | Seviye, şartın sağlandığı kapanışın zamanıyla bir kez yazılır; uzun yokluk, eski dosya, ileri alınmış saat ve düşen portföy sonucu bozmaz; olay ile seviye arasında hata → ikisi de yok |
| T-36 | `level_lock_test` | 1. seviyede zarar kes ve sektör fonu alımı → `levelLocked`, satır yok; v1'den gelen emir tetiklenir ve iptal edilir, sektör fonu satılır |

## 10. Supabase (Faz 7 Bölüm C)

İlk mağaza sürümünde bu bölümün hiçbir parçası yoktur; hesap sonraki sürümle gelir. Misafirin sunucuda kimliği yoktur ([ADR-0013](adr/0013-guest-without-server-identity.md)). Tek tablo vardır: kullanıcı başına defterin tek kopyası. İstemci yayımlanabilir anahtarla (`sb_publishable_…`) doğrudan yazar, bu yüzden RLS açıktır. Takma ad ve profil tablosu yoktur; hiçbir ekran kullanmaz.

```sql
create table public.progress_copies (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  version       bigint not null check (version >= 1),        -- number of uploads
  ledger_schema integer not null check (ledger_schema >= 1), -- user_version of the SQLite file
  market_marker text check (octet_length(market_marker) <= 1024), -- settings.market_marker
  ledger_gz     bytea not null check (octet_length(ledger_gz) <= 2097152), -- gzip(SQLite file)
  updated_at    timestamptz not null default now(),
  constraint ledger_gz_is_gzip check (substr(ledger_gz, 1, 2) = '\x1f8b')
);

alter table public.progress_copies enable row level security;
revoke all on public.progress_copies from public, anon, authenticated, service_role;
grant select, insert, update on public.progress_copies to authenticated;

create policy copies_select_own on public.progress_copies
  for select to authenticated using ((select auth.uid()) = user_id);
create policy copies_insert_own on public.progress_copies
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy copies_update_own on public.progress_copies
  for update to authenticated using ((select auth.uid()) = user_id)
                              with check ((select auth.uid()) = user_id);
-- No delete policy: delete_my_account() removes the user, the copy goes with it.

create function public.check_progress_copy() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' and new.version is distinct from 1 then
    raise exception 'the first version must be 1 but is %', new.version;
  elsif tg_op = 'UPDATE' and new.version is distinct from old.version + 1 then
    raise exception 'version must be % but is %', old.version + 1, new.version;
  end if;
  new.updated_at := now(); -- the server's time, whatever the client sent
  return new;
end $$;
revoke all on function public.check_progress_copy()
  from public, anon, authenticated, service_role;
create trigger check_progress_copy before insert or update on public.progress_copies
  for each row execute function public.check_progress_copy();

create function public.delete_my_account() returns void
language sql security definer set search_path = '' as $$
  delete from auth.users where id = (select auth.uid());
$$;
revoke all on function public.delete_my_account()
  from public, anon, authenticated, service_role;
grant execute on function public.delete_my_account() to authenticated;
```

Bu metin `supabase/migrations/20270104000000_progress.sql` ile aynıdır ve yerelde denenmiştir (`supabase/tests/rls_test.sql`; CI'da `supabase` işi). Canlı bir projeye henüz uygulanmadı. İlk taslaktan farkları:

- **`service_role` da yetkisizdir.** Supabase yeni tabloda üç API rolüne de her hakkı verir (`TRUNCATE` dahil; satır düzeyi güvenlik onu durdurmaz). Gizli anahtar sızsa bile defterler onunla okunamaz. Kullanıcı silmek için bu hak gerekmez.
- **İlk sürüm 1 olmak zorundadır.** Böylece `upsert`, sürümünü bilmediği bir kopyanın yerine geçemez; yükleme ya 1 ile `insert` ya da aşağıdaki `update`'tir.
- **`market_marker` en çok 1024 bayttır** (iz yaklaşık 200 bayt). Sınırsız metin sütunu 2 MiB sınırının etrafından dolaşma yolu olurdu.
- **`ledger_gz` gzip baytlarıyla (`1f 8b`) başlamalıdır.** Yanlış kodlanmış kopya yüklenirken yakalanır, geri yüklenirken değil.
- **Silinmiş hesabın eski oturumu yazamaz:** belirteç bir süre daha geçerlidir ama `auth.users` satırı olmadığından ekleme `23503` verir.

**Kopya:** `VACUUM INTO` ile alınan defter dosyası, gzip'li. Kopyadan `settings` satırları silinir ve `install_id` sıfırlardan oluşan bir değer olur; ikisi de cihazdan çıkmaz. Silinen baytlar boş sayfalarda kalmasın diye kopya ikinci bir `VACUUM INTO` ile yeniden yazılır, sonra gzip'lenir. İndirilen fiyat dosyaları, cihaz bilgisi, konum ve iletişim bilgisi de çıkmaz (NFR-07). Kopyanın boyutu 5.000 işlemlik defterle ölçülür ve buraya yazılır; sınır 2 MiB'dir.

**Yükleme:** ilk kopya `insert` ile, sürüm 1 olarak yazılır; `23505` gelirse başka telefon önce davranmıştır. Sonrakiler (N: telefonun bildiği sürüm):

```
PATCH /rest/v1/progress_copies?version=eq.N&select=version
Prefer: return=representation
{"version": N+1, "ledger_schema": …, "market_marker": …, "ledger_gz": "\\x1f8b…"}
```

REST üzerinden `version = version + 1` yazılamaz, yeni sürümü istemci gönderir. Kullanıcı süzgeci gerekmez, RLS yalnız kendi satırını gösterir. `select=version` yüklenen defterin geri inmesini önler. `ledger_gz` onaltılık metindir (`\x` ile başlar; istek dosyanın yaklaşık iki katıdır). Base64 ya da sayı dizisi gönderilirse sunucu `ledger_gz_is_gzip` ile reddeder. Yanıt `[]` ise araya başka telefon girmiştir. Yalnız oyuncunun işi (emir, ders) "değişti" sayılır; yakalama iki telefonda aynı sonucu verir, sayılmaz.

| Durum | Yapılan |
| --- | --- |
| Hesapta kopya yok | Yükle |
| Hesaptaki sürüm bu telefonun son bildiği sürüm, telefon değişti | Yükle |
| Hesaptaki sürüm bu telefonun son bildiği sürüm, telefon değişmedi | Hiçbir şey |
| Hesaptaki sürüm ileride, telefon değişmedi ya da telefondaki defter boş | İndir |
| İkisi de değişti | Oyuncuya sor |
| Hesaptaki kopya başka piyasanın (`market_marker` farklı) | Piyasa sıfırlama yolu: para taşınmaz, unvan ve dersler taşınır |

**Geri yükleme:** dosya defterin yanına açılır (açılmış hâli en çok 20 MB), açık deftere dokunulmaz. Beklenen şema dışında tablo, tetikleyici ya da görünüm varsa reddedilir. Eski şema §8'deki göçle yükseltilir, daha yenisi `LedgerTooNew` verir. `quick_check` ve A-1…A-14 temizse yeni `install_id` yazılır, eldeki defter `ledger-replaced-<n>` klasörüne taşınır ve kopya yerine geçer. Geri yüklenen deftere `market_marker` buluttaki sütundan yazılır; yazılmazsa defter izsiz sayılır ve bugünkü piyasayı yanlışlıkla benimser. `level_shown`, `tour_done` ve `guest_warned` da yazılır, eski pencereler yeniden çıkmaz. Sonra yakalama kopyanın imlecinden bugüne çalışır (§7).

**İki kopya çakışınca (öneri, Karar 6):** para, hisse ve emirler bütünüyle tek kopyadan gelir, iki defterin parası hiçbir zaman toplanmaz. Unvan, ders ve pop-up kayıtlarında birleşim alınır: eski kopyayı seçmek kazanılmış unvanı geri alamaz. Öbür kopyadan gelen `attained_ms`, `completed_ms` ve `seen_ms` seçilen kopyanın `applied_ms`'iyle sınırlanır (`min`), sonra `attained_ms` seviye sırasıyla azalmaz yapılır (bir öncekinden küçükse onun değeri yazılır). Yoksa A-14 kopyayı reddeder.

RLS testleri yerel Supabase CLI iledir (`npx supabase@3.8.0 test db`): A kullanıcısı B'nin satırını okuyamaz, yazamaz; `anon` rolü hiçbir satırı göremez ve silme işlevini çağıramaz. Lig gelince işlemlerin sunucuda doğrulanması ayrı ADR'dir.

## Karara bağlanan noktalar (2026-12-23)

1. **Fon emri fiyatı:** emirden sonraki ilk günlük NAV (00:00 Türkiye). Tutar o zamana kadar bloke, emir iptal edilebilir. Fonlara zarar kes yok ([ADR-0011](adr/0011-forward-priced-fund-orders.md)).
2. **Uzun kapalılıkta zarar kes:** mum yedeği (§7). Fiyat yaklaşık olur, emir kaybolmaz.
3. **Zarar kes sayısı:** hisse başına tek etkin emir; tam satışta kendiliğinden iptal. Tetik anında elde emirdeki adetten az varsa eldeki kadar satılır; hiç yoksa `void`.
4. **"Emin misin?" ölçüsü:** alım sonrası tek hissenin payı portföyün %50'sini aşınca (§2).
5. **Maliyet yöntemi:** ortalama maliyet, alış komisyonu dahil; satışta orantılı düşülür. Temettü maliyeti düşürmez.
6. **Android yedeği:** kapalı; bulut yedeği ve cihazlar arası aktarım yok ([`guvenlik.md`](guvenlik.md) > Yedekleme).
7. **Son hareketler:** Portföy ekranında son 20 hareket gösterilir (mevcut tablolardan okunur, ek tablo yok).
8. **Veri bitince işlem:** kapalı (`noPrice`); FR-17'deki "işlem çalışır" yalnızca indirilmiş pencere içinde geçerlidir.

Sıfır tutarlı temettüyü motor yayımlamaz (#47); uygulama yine de gelirse `skipped` olarak işler.

## Açık noktalar

- **Eşitleme çakışması (Faz 7, Bölüm C):** §10'daki kural öneridir (oyuncuya sorulur, para tek kopyadan, unvan ve dersler birleşir). Kullanıcı kararı Bölüm C'den önce alınır (Faz 7 planı > Karar 6).
