# Veri modeli (cihaz SQLite + Supabase)

> **Durum: Taslak — Faz 5 öncesi onaylanacak.** Faz 5 planı bu dokümana dayanır; değişiklik önce burada yapılır.

Bu doküman "oyuncunun parası, işlemleri ve ilerlemesi nerede, hangi kısıtla ve hangi işlem sınırıyla saklanır" sorusuna cevap verir. Gerekçeler: para ve yuvarlama kuralı [ADR-0005](adr/0005-integer-kurus-micro-units.md), yerel veritabanı [ADR-0007](adr/0007-on-device-sqlite-drift.md), bulut [ADR-0008](adr/0008-supabase-instead-of-firebase.md). Gereksinimler: `docs/gereksinimler.md` (FR-04…FR-08, FR-13, FR-14, NFR-07, NFR-13).

## 1. Temel kurallar

- **Tek gerçek kaynak cihazdır.** Al-sat telefonda olur, kayıt yerel SQLite'tır (drift). Supabase Faz 7'de yalnızca yedek ve taşımadır.
- **Para tam sayıdır.** Bütün tutarlar `INTEGER` kuruş (`*_kurus`); hisse adedi tam sayı; fon payı `INTEGER` mikro-pay (10⁻⁶ pay); NAV `INTEGER` `nav_e4`. Şemada `REAL` sütun yoktur.
- **Defter değişmez.** `cash_ledger`, `trades` ve `dividend_payouts` yalnızca eklenir; güncelleme ve silme tetikleyiciyle reddedilir. Düzeltme ters kayıtla yapılır; yalnızca temettü satırı ters çevrilebilir, işlemler kesindir.
- **Bağlar veritabanında da denetlenir.** Defter satırının tutarı bağlı olduğu işlemin ya da temettünün tutarına eşit olmak zorundadır (tetikleyici); iş hesabı (komisyon, pay) uygulamadadır, tetikleyicide değil.
- **Fiyat saklanmaz.** Fiyat, mum, haber, bilanço, temettü takvimi ve NAV indirilen dosyalardan okunur (`docs/plan.md` > Çıktı dosyaları). Veritabanında yalnızca bir işlemin gerçekleştiği fiyat kayıt olarak durur.

## 2. Dosyadan okunan değerler ve hesaplar

Motor fiyatı zaten kuruş tamsayı yayımlar; uygulamada ondalıktan dönüşüm yoktur.

| Değer | Kaynak (şema v1) | Birim |
| --- | --- | --- |
| Hisse fiyatı | `ticks/<start_ms>.json.gz`: `prices[id][i]`, an = `start_ms + i·step_ms`; işlem tick'i `i = floor((now − start_ms) / step_ms)` | kuruş |
| Fon NAV | `funds.json`: `{fund_id: [[day_ms, nav_e4]]}`; `day_ms ≤ now` olan en son NAV | TL × 10⁴ |
| Temettü | `corporate.json` > `dividends`: `company_id`, `ex_ms`, `amount_per_share_kurus`; `announce_ms` 400 gün tutulur, ex = duyuru + 2 gün → ex'ten sonra ≈ 398 gün | kuruş/hisse |
| Başlangıç parası | `config/game.json` > `starting_cash` (TL) × 100 | kuruş |

Hesaplar; yuvarlama yönü (`half_up`, `floor`) ADR-0005'teki kuraldır, burada yalnızca nerede uygulandığı yazılır. 2⁶³'ü aşabilecek ara çarpımlar `BigInt` ile yapılır; sonuç `int`'e sığmazsa işlem reddedilir.

| Hesap | Formül |
| --- | --- |
| Hisse brüt tutar | `gross_kurus = qty × price_kurus` |
| Komisyon (alış ve satış ayrı) | `commission_kurus = half_up(gross_kurus / 1000)` |
| Fon alımı (`amount_kurus` girilir) | `qty = floor(amount_kurus × 10⁸ / nav_e4)` mikro-pay; 0 ise red; `gross_kurus = amount_kurus` |
| Fon satışı (`qty` mikro-pay girilir) | `gross_kurus = half_up(qty × nav_e4 / 10⁸)` |
| Satışta düşen maliyet | `removed_cost = half_up(cost_basis_kurus × sell_qty / qty)`; tamamı satılırsa `cost_basis_kurus` |

## 3. ER diyagramı

```mermaid
erDiagram
    meta ||--|| cash_ledger : "initial satırı"
    trades ||--|{ cash_ledger : "trade_id"
    dividend_payouts ||--o| cash_ledger : "dividend_id (paid)"
    cash_ledger ||--o| cash_ledger : "reverses_id"
    stop_orders ||--o| trades : "stop_order_id"
    trades }o--|| positions : "instrument_id (türetilir)"
    progress ||--o{ lesson_progress : ""
```

## 4. Tablolar (SQLite DDL taslağı)

Bağlantı drift `NativeDatabase(file, setup: …)` içinde kurulur; `setup` her açılışta `PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON;` çalıştırır. Uygulamada **tek bağlantı** vardır; bütün yazmalar ondan sırayla geçer.

```sql
-- Single row: install identity (random, not personal) and schema mirror.
CREATE TABLE meta (
  id                  INTEGER PRIMARY KEY CHECK (id = 1),
  schema_version      INTEGER NOT NULL CHECK (schema_version >= 1), -- = PRAGMA user_version
  install_id          TEXT    NOT NULL,                              -- UUID v4
  created_ms          INTEGER NOT NULL,
  starting_cash_kurus INTEGER NOT NULL CHECK (starting_cash_kurus > 0)
);

CREATE TABLE trades (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  client_order_id  TEXT    NOT NULL UNIQUE,      -- UUID v4 (user) or 'stop:<stop_orders.id>'
  time_ms          INTEGER NOT NULL,             -- market time of the priced tick / NAV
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
  CHECK ((instrument_kind = 'stock') = (price_kurus IS NOT NULL AND nav_e4 IS NULL)),
  CHECK ((instrument_kind = 'fund')  = (nav_e4 IS NOT NULL AND price_kurus IS NULL)),
  CHECK (instrument_kind = 'fund' OR gross_kurus = qty * price_kurus),
  CHECK ((source = 'stop_loss') = (stop_order_id IS NOT NULL)),
  CHECK (source = 'user' OR (side = 'sell' AND instrument_kind = 'stock'))
);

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
);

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
);
CREATE UNIQUE INDEX one_initial ON cash_ledger(kind) WHERE kind = 'initial';
CREATE UNIQUE INDEX one_row_per_trade_kind ON cash_ledger(trade_id, kind) WHERE trade_id IS NOT NULL;

-- Cache of what trades imply; mutable, checked by audit A-3.
CREATE TABLE positions (
  instrument_id    TEXT    PRIMARY KEY,         -- company and fund ids are unique across universe
  instrument_kind  TEXT    NOT NULL CHECK (instrument_kind IN ('stock','fund')),
  qty              INTEGER NOT NULL CHECK (qty >= 0),      -- oversell guard (2nd layer)
  cost_basis_kurus INTEGER NOT NULL CHECK (cost_basis_kurus >= 0),
  CHECK (qty > 0 OR cost_basis_kurus = 0)
);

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
);

CREATE TABLE progress (
  id    INTEGER PRIMARY KEY CHECK (id = 1),
  level INTEGER NOT NULL CHECK (level >= 1)
);
CREATE TABLE lesson_progress (
  lesson_id    TEXT    PRIMARY KEY,
  completed_ms INTEGER NOT NULL
);
CREATE TABLE settings (           -- device-local preferences, never synced
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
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
  OR NEW.qty IS NOT OLD.qty OR NEW.trigger_price_kurus IS NOT OLD.trigger_price_kurus
  OR NEW.instrument_id IS NOT OLD.instrument_id OR NEW.created_ms IS NOT OLD.created_ms
  OR NEW.client_order_id IS NOT OLD.client_order_id
BEGIN SELECT RAISE(ABORT, 'stop_order_transition'); END;
CREATE TRIGGER stop_orders_no_delete BEFORE DELETE ON stop_orders
BEGIN SELECT RAISE(ABORT, 'stop_orders_no_delete'); END;
```

## 5. Değişmezler ve denetim sorguları

Her değişmezin bir denetim sorgusu (A-n) vardır; sağlıklı veritabanında **hiç satır döndürmez**. T-02 ve T-17 bütün A-1…A-10 sorgularını çalıştırır; diğer testler sonunda aynı seti çalıştırır.

| # | Değişmez | Veritabanı uygulaması |
| --- | --- | --- |
| I-1 | Nakit = `SUM(amount_kurus)` = son `balance_after_kurus` | `cash_ledger_balance` |
| I-2 | Nakit hiçbir an eksi olmaz | `CHECK (balance_after_kurus >= 0)` |
| I-3 | `positions.qty` = Σ alım − Σ satım (araç başına, iki yönde) | denetim + `changes() = 1` (§6) |
| I-4 | Hiçbir anda adet eksi olmaz (açığa satış yok) | `positions CHECK (qty >= 0)` |
| I-5 | Her işlemin tam bir `buy`/`sell` satırı ve komisyon > 0 ise tam bir `commission` satırı vardır; tutarları işlemden gelir | `one_row_per_trade_kind`, `cash_ledger_matches_trade` |
| I-6 | Defter, işlemler ve temettü kayıtları silinmez, değişmez | `*_no_update`, `*_no_delete` |
| I-7 | Bir emir tek kez uygulanır | `trades.client_order_id UNIQUE` |
| I-8 | Ödenen temettünün tam bir defter satırı vardır, atlananın yoktur; tetiklenen zarar kesin tam bir satışı vardır | `UNIQUE(company_id, ex_ms)`, `dividend_id UNIQUE`, `stop_order_id UNIQUE`, `cash_ledger_matches_dividend` |
| I-9 | Defterde piyasa zamanı geri gitmez | `cash_ledger_monotonic` |
| I-10 | İlk satır tek `initial` satırıdır ve `meta.starting_cash_kurus`'a eşittir | `one_initial` + ilk açılış işlemi (§6) |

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
-- A-5 each trade has its cash rows
SELECT t.id FROM trades t
WHERE (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = t.side) <> 1
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id AND l.kind = 'commission')
      <> (t.commission_kurus > 0)
   OR (SELECT COUNT(*) FROM cash_ledger l WHERE l.trade_id = t.id)
      <> 1 + (t.commission_kurus > 0);
-- A-6 dangling references (a deleted trade or payout leaves its ledger row orphaned;
--      a deleted middle ledger row breaks A-1; tests also compare a hash of the earlier rows)
SELECT "table", rowid, parent FROM pragma_foreign_key_check;
-- A-7 duplicate orders
SELECT client_order_id FROM trades GROUP BY client_order_id HAVING COUNT(*) > 1;
-- A-8 dividends and stop orders consistent with ledger and trades
SELECT 'payout', p.id FROM dividend_payouts p
WHERE (p.status = 'paid') <> EXISTS (SELECT 1 FROM cash_ledger l WHERE l.dividend_id = p.id)
UNION ALL
SELECT 'stop', s.id FROM stop_orders s
WHERE (s.status = 'triggered') <> EXISTS (SELECT 1 FROM trades t WHERE t.stop_order_id = s.id);
-- A-9 time order
SELECT id FROM (SELECT id, time_ms, LAG(time_ms) OVER (ORDER BY id) AS prev FROM cash_ledger)
WHERE time_ms < prev;
-- A-10 initial row
SELECT 1 WHERE (SELECT COUNT(*) FROM meta) <> 1
   OR (SELECT kind FROM cash_ledger ORDER BY id LIMIT 1) IS NOT 'initial'
   OR (SELECT COUNT(*) FROM cash_ledger WHERE kind = 'initial') <> 1
   OR (SELECT amount_kurus FROM cash_ledger WHERE kind = 'initial')
      IS NOT (SELECT starting_cash_kurus FROM meta);
```

## 6. İşlem sınırları (transaction)

Her işlem drift `transaction(() async { … })` ile yazılır; drift yalnızca kendi `transaction()` çağrılarını sıraya koyar, bu yüzden elle `BEGIN` yazılmaz (aradaki başka sorgular işleme karışabilir). drift varsayılan (ertelenmiş) `BEGIN` kullanır; tek bağlantı kuralı (§4) eşzamanlı yazıcıyı dışladığı için bu güvenlidir. İşlev içinde istisna → drift `ROLLBACK` yapar, veritabanı değişmez. Faz 5 denetimi: drift'in `BEGIN IMMEDIATE`'i doğrudan sunup sunmadığına bakılır; sunuyorsa o kullanılır.

**İlk açılış:** `transaction` içinde `INSERT meta` → `INSERT cash_ledger (initial, +starting_cash_kurus)` → `INSERT progress (level 1)`. `meta` satırı yoksa açılış bu işlemi çalıştırır; yarım kalırsa ikisi de yoktur ve sonraki açılış yeniden dener.

**AL / SAT (hisse ve fon):** emir kimliği (`client_order_id`, UUID v4) onay penceresi açılırken üretilir; çift dokunuş aynı kimliği gönderir.

1. `transaction` başlar (2-9 adımları onun içindedir).
2. `SELECT id FROM trades WHERE client_order_id = ?` → varsa `ROLLBACK`, var olan işlem sonuç olarak döner (hata değil).
3. Bekleyen olayları bu işlemin tick anına kadar uygula (§7). Uygulanamayan olay kalırsa → red (`events_pending`).
4. Fiyatı dosyadan al (§2); `now`'ı kapsayan tick ya da NAV yoksa red (`no_price`).
5. `gross_kurus`, `commission_kurus` hesapla (§2).
6. AL: `balance < gross + commission` → red (`insufficient_cash`, FR-04). SAT: `positions.qty < qty` ya da satır yok → red (`insufficient_qty`).
7. `INSERT INTO trades …`
8. `INSERT INTO cash_ledger` AL: `buy −gross`, sonra `commission −commission_kurus` (yalnızca > 0); SAT: `sell +gross`, sonra `commission`. `balance_after_kurus` bir önceki satırdan hesaplanır; tutarı tetikleyici yeniden denetler.
9. Pozisyon: AL `INSERT … ON CONFLICT(instrument_id) DO UPDATE SET qty = qty + ?, cost_basis_kurus = cost_basis_kurus + gross + commission`; SAT `UPDATE positions SET qty = qty − ?, cost_basis_kurus = cost_basis_kurus − removed_cost WHERE instrument_id = ? AND qty >= ?`. SAT'ta `changes()` tam 1 değilse `ROLLBACK`.
10. İşlev biter, drift `COMMIT` yapar.

Satış komisyonu brütü aşamaz (g ≥ 1 için `half_up(g/1000) ≤ g`); satış nakdi eksiye düşüremez.

**Zarar kes emri:** oluşturma tek işlem, `qty ≤ positions.qty` kontrolüyle; iptal `status = 'cancelled'`, `closed_ms = now`.

## 7. Geriye dönük olaylar (zarar kes, temettü)

Uygulama açılışında, her yeni tick'te ve AL/SAT'ın 3. adımında aynı yordam çalışır (AL/SAT dışında kendi drift `transaction`'ıyla):

1. `last_ms` = son defter satırının `time_ms` değeri; olay aralığı `(last_ms, hedef]` (hedef = `now` ya da işlemin tick anı).
2. Aday olaylar:
   - **Temettü:** `corporate.json` > `dividends` içinde `ex_ms` aralıkta olan ve o anda elde hisse bulunan şirketler. Hak adedi `trades.time_ms < ex_ms` olan işlemlerden hesaplanır (FR-07; ex tick'inde alınan hisse hak kazanmaz).
   - **Zarar kes:** her `active` emir için aralıktaki ilk tick, `price ≤ trigger_price_kurus` ve tick anı `> created_ms`; satış fiyatı o tick'in fiyatı (FR-05). Tick yoksa mum yedeği (Açık noktalar 1).
3. Olaylar `(time_ms, tür)` sırasıyla uygulanır; aynı anda temettü önce (ex anında elde olan hak kazanır).
4. Temettü: `INSERT INTO dividend_payouts (…) VALUES (…) ON CONFLICT DO NOTHING RETURNING id`. Satır dönmezse olay zaten işlenmiştir, atlanır. `amount_per_share_kurus = 0` ise `status = 'skipped'`, defter satırı yazılmaz; değilse `status = 'paid'` ve `cash_ledger dividend` satırı.
5. Zarar kes: satılan adet = `min(stop.qty, o andaki qty)`; 0 ise `status = 'void'`. Değilse §6 adım 5 (tutar), sonra `INSERT INTO trades … ON CONFLICT DO NOTHING RETURNING id` (`client_order_id = 'stop:<id>'`, `source = 'stop_loss'`, `stop_order_id = id`). Satır dönmezse satış zaten yazılmıştır: defter ve pozisyon adımları atlanır. Dönerse defter ve pozisyon adımları (§6 adım 8-9), ardından `status = 'triggered'`, `closed_ms = tick anı`.
6. Bir olayın fiyatı ne tick'te ne mum yedeğinde bulunursa yordam o olayda durur ve uygulanan kısmı işler. Defter zamanı uygulanmamış bir olayı asla geçmez: o andan sonraki AL/SAT `events_pending` hatasıyla reddedilir ("veri bekleniyor"), veri inince yeniden denenir.

Tekrar çalışma güvenlidir: yinelenen olay `ON CONFLICT DO NOTHING` ile sessizce atlanır (istisna yakalanmaz); `last_ms` uygulanmış olayları aralığın dışında bırakır.

## 8. Şema göçleri

- drift `schemaVersion` = `PRAGMA user_version`; `meta.schema_version` aynı değeri taşır, açılışta karşılaştırılır (uyuşmazlık → yazma yok, hata ekranı).
- Göç `MigrationStrategy.onUpgrade` + `stepByStep`, sürüm başına bir adım, tek işlem içinde. Göçten önce `VACUUM INTO` ile yedek alınır; başarılı açılıştan sonra silinir.
- Her sürümün şeması `drift_dev schema dump` ile `app/drift_schemas/` altına konur; her göç için `SchemaVerifier` testi: eski sürüm + örnek veri → yeni sürüm, şema eşleşir ve A-1…A-10 boş döner.
- Göç asla satır silmez; `cash_ledger`, `trades`, `dividend_payouts` satırları göçten önce ve sonra aynıdır (T-16).
- Cihazda daha yeni bir şema varsa (eski uygulama sürümü) veritabanı açılmaz, güncelleme istenir.

## 9. Faz 5 test listesi

Konum `app/test/data/`. `docs/test-stratejisi.md` bu listeye bağlantı verir, tekrar yazmaz. Her test sonunda A-1…A-10 çalışır.

| # | Test | Beklenen |
| --- | --- | --- |
| T-01 | `trade_exception_mid_transaction_rolls_back` | 8. adımdan sonra hata fırlatılır; `trades`, `cash_ledger`, `positions` değişmez |
| T-02 | `killed_process_mid_trade_keeps_invariants` | Ayrı süreç döngüde işlem yazarken öldürülür (SIGKILL); yeniden açılışta A-1…A-10 boş, son işlem ya tam vardır ya yoktur |
| T-03 | `buy_writes_trade_ledger_position_consistently` | FR-04 örneği: 100.000,00 TL, 10 × 42,10 → nakit 9.957.858 kuruş, adet 10, maliyet 42.142 |
| T-04 | `duplicate_client_order_id_applies_once` | Aynı kimlikle iki gönderim → tek `trades` satırı, ikinci çağrı ilk işlemi döner |
| T-05 | `commission_rounding_boundaries` | brüt 42.500 → 43 (0,425 → 0,43); 42.400 → 42 (0,424 → 0,42); 500 → 1; 499 → 0; 1 → 0 |
| T-06 | `fund_units_floor_and_zero_rejected` | 100,00 TL @ `nav_e4` 30.000 → 33.333.333 mikro-pay; 0 paya düşen tutar reddedilir |
| T-07 | `insufficient_cash_rejected` | Nakit < brüt + komisyon → `insufficient_cash`, satır yazılmaz; doğrudan SQL ile eksi bakiye `CHECK` ile reddedilir |
| T-08 | `oversell_rejected` | Eldekinden fazla SAT → `insufficient_qty`; `changes() = 0` → `ROLLBACK`; doğrudan SQL ile `qty < 0` reddedilir |
| T-09 | `retroactive_stop_loss_applied_once` | Kapalıyken tetik; yordam iki kez → tek satış, tetik tick'inin fiyatından, `status = 'triggered'` |
| T-10 | `dividend_applied_once_with_qty_at_ex` | Yordam iki kez → tek ödeme; ex anında alınan hisse hak kazanmaz |
| T-11 | `append_only_tables_reject_update_delete` | `cash_ledger`, `trades`, `dividend_payouts` üzerinde `UPDATE`/`DELETE` → `*_append_only` |
| T-12 | `events_applied_in_time_order` | Zarar kes ex'ten önce tetiklenirse temettü ödenmez, sonra ise ödenir; geri giden zaman `ledger_time_backwards` |
| T-13 | `ledger_rows_must_match_source` | Yanlış `balance_after_kurus` → `ledger_balance_mismatch`; işlemle uyuşmayan tutar/zaman → `ledger_trade_mismatch`; temettüyle uyuşmayan → `ledger_dividend_mismatch`; `initial`, `buy`, `sell` ya da `commission` satırının tersi → `reversal_mismatch` |
| T-14 | `fund_round_trip_never_gains` | Rastgele tutar ve NAV: aynı NAV'da al-sat geliri ≤ ödenen tutar |
| T-15 | `overflow_uses_bigint_or_rejects` | Çok büyük pay × NAV doğru hesaplanır ya da reddedilir, sessiz taşma yok |
| T-16 | `migration_vN_to_vN+1_preserves_ledger` | Her göç için; `SchemaVerifier` + değişmez tablolar aynı |
| T-17 | `random_operation_sequences_keep_invariants` | Tohumlu rastgele AL/SAT/zarar kes/temettü/hata dizileri (≥ 1.000 adım); her adımdan sonra A-1…A-10 boş |
| T-18 | `stop_order_transition_rules` | `triggered`/`cancelled`/`void` emir değişmez; tetik fiyatı değiştirilemez |
| T-19 | `rounding_vectors_match_engine` | Ortak test vektörleri Dart ve Python'da aynı sonucu verir (ADR-0005) |
| T-20 | `zero_dividend_skipped_once` | `amount_per_share_kurus = 0` → `skipped` satırı, defter satırı yok; yordam iki kez → tek satır |
| T-21 | `trade_rejected_while_event_unapplied` | Tetiklenen zarar kesin fiyatı yok → AL/SAT `events_pending`, defter değişmez; veri gelince olay sonra işlem uygulanır |
| T-22 | `first_run_is_atomic` | İlk açılış işleminin ortasında hata → `meta` ve `initial` satırı yok; yeniden açılış ikisini birlikte yazar |

## 10. Supabase (Faz 7, taslak)

Yalnızca iki tablo; istemci `anon` anahtarıyla doğrudan yazar, bu yüzden her tabloda RLS açıktır. Misafir anonim girişle `authenticated` rolündedir (ADR-0008).

```sql
create table public.profiles (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  nickname   text check (nickname is null or char_length(nickname) between 2 and 20),
  created_at timestamptz not null default now()
);

create table public.progress_snapshots (
  user_id        uuid primary key references auth.users(id) on delete cascade,
  schema_version integer not null check (schema_version >= 1),
  version        bigint  not null check (version >= 1),           -- optimistic concurrency
  payload_gz     bytea   not null check (octet_length(payload_gz) <= 2097152), -- gzip(JSON)
  updated_at     timestamptz not null default now()
);

alter table public.profiles           enable row level security;
alter table public.progress_snapshots enable row level security;
revoke all on public.profiles, public.progress_snapshots from anon;

create policy profiles_select_own on public.profiles
  for select to authenticated using ((select auth.uid()) = user_id);
create policy profiles_insert_own on public.profiles
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy profiles_update_own on public.profiles
  for update to authenticated using ((select auth.uid()) = user_id)
                              with check ((select auth.uid()) = user_id);

create policy snapshots_select_own on public.progress_snapshots
  for select to authenticated using ((select auth.uid()) = user_id);
create policy snapshots_insert_own on public.progress_snapshots
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy snapshots_update_own on public.progress_snapshots
  for update to authenticated using ((select auth.uid()) = user_id)
                              with check ((select auth.uid()) = user_id);
-- No delete policy: account deletion goes through a server-side function (Faz 7).
```

**Eşitleme:** `payload` JSON olarak üretilir, gzip'lenir; yükleme `update … set payload_gz = ?, version = version + 1 where user_id = auth.uid() and version = ?`; 0 satır → çakışma (Açık noktalar 3). Defter her işlemde 2-3 satır büyür; yükleme boyutu Faz 7'de ölçülür, 2 MiB sınırına yaklaşırsa özetleme ayrı iş olur.

| Buluta gider (`payload`) | Cihazdan çıkmaz |
| --- | --- |
| `meta` (`install_id` hariç), `cash_ledger`, `trades`, `positions`, `stop_orders`, `dividend_payouts`, `progress`, `lesson_progress`, `schema_version` | `settings`, `install_id`, indirilen fiyat dosyaları, cihaz bilgisi, konum, iletişim bilgisi; `profiles`'ta takma ad dışında kişisel veri yok (NFR-07) |

Geri yüklemede `payload` boş bir veritabanına tek işlemde yazılır; A-1…A-10'dan biri satır döndürürse geri alınır. RLS testleri yerel Supabase CLI ile: A kullanıcısı B'nin satırını okuyamaz, yazamaz; `anon` rolü hiçbir satırı göremez. Lig gelince işlemlerin sunucuda doğrulanması ayrı ADR'dir.

## Açık noktalar

Taslakta seçildi; Faz 5 planı onayında kesinleşir.

1. **Uzun kapalılıkta zarar kes (gereksinimler açık soru 9):** tick dosyaları yalnızca son 2 günü kapsar. Öneri: tick yoksa en ince mevcut mum (1 dk → 1 sa → 1 gün); tetik = `low ≤ tetik` olan ilk kova; fiyat = kova açılışı tetiğin altındaysa açılış, değilse tetik fiyatı. Temettü kayıtları ex'ten sonra ≈ 398 gün dosyada durur; daha uzun kapalılıkta kaçan temettü bulunamaz.
2. **Veri penceresinin dışında işlem:** `now`'ı kapsayan tick yoksa AL/SAT kapalıdır (`no_price`); FR-17'deki "işlem çalışır" yalnızca indirilmiş pencere içinde geçerlidir.
3. **Eşitleme çakışması:** sürüm uyuşmazlığında "bu cihaz / bulut" seçimi kullanıcıya sorulur (planda "son yazan kazanır" yazıyordu); kullanıcı onayı gerekir.
4. **Maliyet yöntemi:** ortalama maliyet, alış komisyonu maliyete dahil; satışta orantılı düşülür.
5. **Fon işlem fiyatı:** `day_ms ≤ now` olan son NAV (bilinen fiyat). Fonlara zarar kes yok.
6. **Zarar kes adedi:** tetik anında eldeki adetten fazlaysa eldeki kadar satılır; elde yoksa `void`.
7. **Sıfır temettü:** motor 0 tutarlı temettü yayımlamamalı (backlog'a yazılacak); yayımlarsa uygulama `skipped` olarak işler.
