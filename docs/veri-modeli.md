# Veri modeli (cihaz SQLite + Supabase)

> **Durum: Taslak — Faz 5 öncesi onaylanacak.** Faz 5 planı bu dokümana dayanır; değişiklik önce burada yapılır.

Bu doküman "oyuncunun parası, işlemleri ve ilerlemesi nerede, hangi kısıtla ve hangi işlem sınırıyla saklanır" sorusuna cevap verir. Gerekçeler: para kuralı [ADR-0005](adr/0005-integer-kurus-micro-units.md), yerel veritabanı [ADR-0007](adr/0007-on-device-sqlite-drift.md), bulut [ADR-0008](adr/0008-supabase-instead-of-firebase.md). Gereksinimler: `docs/gereksinimler.md` (FR-04…FR-08, FR-13, FR-14, NFR-07, NFR-13).

## 1. Temel kurallar

- **Tek gerçek kaynak cihazdır.** Al-sat telefonda olur, kayıt yerel SQLite'tır (drift). Supabase Faz 7'de yalnızca yedek ve taşımadır.
- **Para tam sayıdır.** Bütün tutarlar `INTEGER` kuruş (`*_kurus`); hisse adedi tam sayı; fon payı `INTEGER` mikro-pay (10⁻⁶ pay); NAV `INTEGER` `nav_e4`. Şemada `REAL` sütun yoktur.
- **Defter değişmez.** `cash_ledger` ve `trades` yalnızca eklenir; güncelleme ve silme tetikleyiciyle reddedilir. Düzeltme ters kayıtla yapılır.
- **Fiyat saklanmaz.** Fiyat, mum, haber, bilanço, temettü takvimi ve NAV indirilen dosyalardan okunur (`docs/plan.md` > Çıktı dosyaları). Veritabanında yalnızca bir işlemin gerçekleştiği fiyat kayıt olarak durur.

## 2. Dosyadan okunan değerler ve hesap kuralları

Motor fiyatı zaten kuruş tamsayı yayımlar; uygulamada ondalıktan dönüşüm yoktur.

| Değer | Kaynak (şema v1) | Birim |
| --- | --- | --- |
| Hisse fiyatı | `ticks/<start_ms>.json.gz`: `prices[id][i]`, an = `start_ms + i·step_ms` | kuruş |
| Fon NAV | `funds.json`: `{fund_id: [[day_ms, nav_e4]]}`; işlem anında `day_ms ≤ now` olan en son NAV | TL × 10⁴ |
| Temettü | `corporate.json` > `dividends`: `company_id`, `ex_ms`, `amount_per_share_kurus` | kuruş/hisse |
| Başlangıç parası | `config/game.json` > `starting_cash` (TL) × 100 | kuruş |

İşlem fiyatı: `now` anını içeren tick, `i = floor((now − start_ms) / step_ms)`. İşlemin `time_ms` değeri o tick'in anıdır.

**Yuvarlama yardımcısı** (tek yerde, Dart ve Python aynı test vektörleriyle): `div_half_up(a, b) = (2a + b) ~/ (2b)` (a ≥ 0, b > 0); `div_floor(a, b) = a ~/ b`. Çarpımı 2⁶³'ü aşabilecek ara hesaplar `BigInt` ile yapılır; sonuç `int`'e sığmazsa işlem reddedilir.

| Hesap | Formül |
| --- | --- |
| Hisse brüt tutar | `gross_kurus = qty × price_kurus` (tam) |
| Komisyon (alış ve satış ayrı) | `commission_kurus = div_half_up(gross_kurus, 1000)` → 42.500 kuruş brüt (0,425 TL komisyon) → 43; 42.400 → 42 |
| Fon alımı (tutar `amount_kurus` girilir) | `units_micro = div_floor(amount_kurus × 10⁸, nav_e4)`; `units_micro = 0` ise reddedilir; `gross_kurus = amount_kurus` |
| Fon satışı (`units_micro` girilir) | `gross_kurus = div_half_up(units_micro × nav_e4, 10⁸)` |
| Satışta düşen maliyet | `removed_cost = div_half_up(cost_basis_kurus × sell_qty, qty)`; tamamı satılırsa `removed_cost = cost_basis_kurus` |

Not: 10⁸ = kuruş→TL (10²) × mikro-pay (10⁶) ÷ `nav_e4` ölçeği (10⁴). Örnek: 100,00 TL (10.000 kuruş), NAV 1,0000 (`nav_e4` = 10.000) → 10⁸ mikro-pay = 1 pay. Pay aşağı yuvarlandığı için satış geliri hiçbir zaman ödenen tutarı aşmaz (test T-14).

## 3. ER diyagramı

```mermaid
erDiagram
    meta ||--o{ cash_ledger : "başlangıç kaydı"
    trades ||--|{ cash_ledger : "trade_id"
    dividend_payouts ||--|| cash_ledger : "dividend_id"
    cash_ledger ||--o| cash_ledger : "reverses_id"
    stop_orders ||--o| trades : "stop_order_id"
    trades }o--|| positions : "instrument_id (türetilir)"
    progress ||--o{ lesson_progress : ""
```

## 4. Tablolar (SQLite DDL taslağı)

Bağlantı açılışında (drift `beforeOpen`): `PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA foreign_keys=ON;`. Bütün yazmalar tek bir drift bağlantısından sırayla geçer.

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

CREATE TABLE dividend_payouts (
  id                     INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id             TEXT    NOT NULL,
  ex_ms                  INTEGER NOT NULL,
  qty_held               INTEGER NOT NULL CHECK (qty_held > 0),
  amount_per_share_kurus INTEGER NOT NULL CHECK (amount_per_share_kurus > 0),
  amount_kurus           INTEGER NOT NULL CHECK (amount_kurus = qty_held * amount_per_share_kurus),
  UNIQUE (company_id, ex_ms)                    -- one dividend is paid at most once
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
  CHECK (kind <> 'initial'    OR (amount_kurus > 0 AND trade_id IS NULL AND dividend_id IS NULL)),
  CHECK (kind <> 'buy'        OR (amount_kurus < 0 AND trade_id IS NOT NULL)),
  CHECK (kind <> 'sell'       OR (amount_kurus > 0 AND trade_id IS NOT NULL)),
  CHECK (kind <> 'commission' OR (amount_kurus < 0 AND trade_id IS NOT NULL)),
  CHECK (kind <> 'dividend'   OR (amount_kurus > 0 AND dividend_id IS NOT NULL)),
  CHECK ((kind = 'reversal') = (reverses_id IS NOT NULL))
);
CREATE UNIQUE INDEX one_initial ON cash_ledger(kind) WHERE kind = 'initial';
CREATE UNIQUE INDEX one_row_per_trade_kind ON cash_ledger(trade_id, kind) WHERE trade_id IS NOT NULL;

-- Cache of what trades imply; mutable, checked by invariant I-3.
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
-- Append-only ledger and trades.
CREATE TRIGGER cash_ledger_no_update BEFORE UPDATE ON cash_ledger
BEGIN SELECT RAISE(ABORT, 'ledger_append_only'); END;
CREATE TRIGGER cash_ledger_no_delete BEFORE DELETE ON cash_ledger
BEGIN SELECT RAISE(ABORT, 'ledger_append_only'); END;
CREATE TRIGGER trades_no_update BEFORE UPDATE ON trades
BEGIN SELECT RAISE(ABORT, 'trades_append_only'); END;
CREATE TRIGGER trades_no_delete BEFORE DELETE ON trades
BEGIN SELECT RAISE(ABORT, 'trades_append_only'); END;
CREATE TRIGGER dividend_payouts_no_change BEFORE UPDATE ON dividend_payouts
BEGIN SELECT RAISE(ABORT, 'payouts_append_only'); END;
CREATE TRIGGER dividend_payouts_no_delete BEFORE DELETE ON dividend_payouts
BEGIN SELECT RAISE(ABORT, 'payouts_append_only'); END;

-- Running balance must equal previous balance + amount (cached balance, checked on write).
CREATE TRIGGER cash_ledger_balance BEFORE INSERT ON cash_ledger
WHEN NEW.balance_after_kurus IS NOT
     COALESCE((SELECT balance_after_kurus FROM cash_ledger ORDER BY id DESC LIMIT 1), 0)
     + NEW.amount_kurus
BEGIN SELECT RAISE(ABORT, 'ledger_balance_mismatch'); END;

-- Market time never goes backwards in the ledger (events are applied in order).
CREATE TRIGGER cash_ledger_monotonic BEFORE INSERT ON cash_ledger
WHEN NEW.time_ms < COALESCE((SELECT MAX(time_ms) FROM cash_ledger), NEW.time_ms)
BEGIN SELECT RAISE(ABORT, 'ledger_time_backwards'); END;

-- A reversal is the exact negation of the row it reverses.
CREATE TRIGGER cash_ledger_reversal BEFORE INSERT ON cash_ledger
WHEN NEW.kind = 'reversal' AND NEW.amount_kurus IS NOT
     -(SELECT amount_kurus FROM cash_ledger WHERE id = NEW.reverses_id)
BEGIN SELECT RAISE(ABORT, 'reversal_mismatch'); END;

-- Stop orders: only active -> triggered | cancelled | void; other columns frozen.
CREATE TRIGGER stop_orders_transition BEFORE UPDATE ON stop_orders
WHEN OLD.status <> 'active' OR NEW.status = 'active'
  OR NEW.qty IS NOT OLD.qty OR NEW.trigger_price_kurus IS NOT OLD.trigger_price_kurus
  OR NEW.instrument_id IS NOT OLD.instrument_id OR NEW.created_ms IS NOT OLD.created_ms
BEGIN SELECT RAISE(ABORT, 'stop_order_transition'); END;
CREATE TRIGGER stop_orders_no_delete BEFORE DELETE ON stop_orders
BEGIN SELECT RAISE(ABORT, 'stop_orders_no_delete'); END;
```

## 5. Değişmezler (invariant)

Her biri bir kısıtla ya da adı verilen bir testle uygulanır; T-xx testleri §9'dadır.

| # | Değişmez | Uygulayan |
| --- | --- | --- |
| I-1 | Nakit = `SUM(cash_ledger.amount_kurus)` = son satırın `balance_after_kurus` | `cash_ledger_balance` tetikleyicisi; T-03, T-17 |
| I-2 | Nakit ≥ 0 | `CHECK (balance_after_kurus >= 0)`; uygulamada ön kontrol; T-07 |
| I-3 | `positions.qty` = Σ alım `qty` − Σ satım `qty` (araç başına) | T-03, T-17 (SQL denetim sorgusu) |
| I-4 | Pozisyon adedi ≥ 0 (açığa satış yok) | `CHECK (qty >= 0)`; uygulamada ön kontrol; T-08 |
| I-5 | Her işlemin nakit karşılığı tam: alımda `buy = −gross`, `commission = −commission_kurus` (>0 ise); satımda `sell = +gross` | `one_row_per_trade_kind` + T-03 |
| I-6 | Defter ve işlemler değişmez | `*_no_update`, `*_no_delete` tetikleyicileri; T-11 |
| I-7 | Bir emir tek kez uygulanır | `trades.client_order_id UNIQUE`; T-04 |
| I-8 | Bir zarar kes en çok bir satış üretir; bir temettü en çok bir kez ödenir | `trades.stop_order_id UNIQUE`, `dividend_payouts UNIQUE(company_id, ex_ms)`, `cash_ledger.dividend_id UNIQUE`; T-09, T-10 |
| I-9 | Defterde piyasa zamanı geri gitmez | `cash_ledger_monotonic`; T-12 |
| I-10 | Tam başlangıç kaydı: tek `initial` satırı = `meta.starting_cash_kurus` | `one_initial` + T-03 |

Denetim sorgusu (I-3, test ve hata ayıklama için):

```sql
SELECT p.instrument_id
FROM positions p
LEFT JOIN (SELECT instrument_id,
                  SUM(CASE side WHEN 'buy' THEN qty ELSE -qty END) AS q
           FROM trades GROUP BY instrument_id) t USING (instrument_id)
WHERE p.qty <> COALESCE(t.q, 0);   -- must return no rows (and vice versa for trades without a position row)
```

## 6. İşlem sınırları (transaction)

Emir kimliği (`client_order_id`, UUID v4) onay penceresi açılırken üretilir; çift dokunuş aynı kimliği gönderir. Her adım tek bir işlemin içindedir; herhangi bir adımda hata → `ROLLBACK`, veritabanı değişmez.

**AL / SAT (hisse ve fon):**

1. `BEGIN IMMEDIATE`
2. `SELECT id FROM trades WHERE client_order_id = ?` → varsa `ROLLBACK`, var olan işlem sonuç olarak döner (hata değil).
3. Bekleyen olayları uygula (§7), `time_ms ≤` bu işlemin tick anı.
4. Fiyatı dosyadan al (§2); dosyada `now`'ı kapsayan tick ya da NAV yoksa reddet (`no_price`).
5. `gross_kurus`, `commission_kurus` hesapla (§2).
6. AL: `balance < gross + commission` → reddet (`insufficient_cash`, FR-04). SAT: `positions.qty < qty` → reddet (`insufficient_qty`).
7. `INSERT INTO trades …`
8. `INSERT INTO cash_ledger` AL: `buy −gross`, sonra `commission −commission` (yalnızca > 0). SAT: `sell +gross`, sonra `commission`. Her satırın `balance_after_kurus` değeri bir öncekinden hesaplanır.
9. `positions` UPSERT: AL `qty += q`, `cost_basis += gross + commission`; SAT `qty −= q`, `cost_basis −= removed_cost` (§2).
10. `COMMIT`

Satış komisyonu brütü aşamaz (`div_half_up(g, 1000) ≤ g`, g ≥ 1), bu yüzden satış nakdi eksiye düşüremez.

**Zarar kes emri oluşturma/iptal:** tek işlem; oluşturmada `qty ≤ positions.qty` kontrolü; iptal `status = 'cancelled'`, `closed_ms = now`.

## 7. Geriye dönük olaylar (zarar kes, temettü)

Uygulama açılışında, her yeni tick'te ve her AL/SAT'ın 3. adımında aynı yordam çalışır; tek işlem içindedir:

1. `last_ms` = defterdeki en büyük `time_ms`; olay aralığı `(last_ms, now]`.
2. Aday olaylar:
   - **Temettü:** `corporate.json` > `dividends` içinde `ex_ms` bu aralıkta olan ve elde hisse bulunan şirketler. Hak `trades.time_ms < ex_ms` olan işlemlerle hesaplanan adettir (FR-07; ex tick'inde alınan hisse hak kazanmaz).
   - **Zarar kes:** her `active` emir için aralıktaki ilk tick, `price ≤ trigger_price_kurus` ve tick anı `> created_ms`. Satış fiyatı o tick'in fiyatıdır (kayma olabilir, FR-05).
3. Olaylar `(time_ms, tür)` sırasıyla uygulanır; aynı anda temettü önce gelir (ex anında elde olan hak kazanır).
4. Temettü: `INSERT dividend_payouts` + `cash_ledger dividend`. UNIQUE çakışırsa olay zaten uygulanmıştır, atlanır.
5. Zarar kes: satılan adet = `min(stop.qty, o andaki qty)`. 0 ise `status = 'void'`. Değilse §6'daki satış adımları 5-9, `client_order_id = 'stop:<id>'`, `source = 'stop_loss'`, `stop_order_id = id`; ardından `status = 'triggered'`, `closed_ms = tick anı`.
6. Fiyatı bulunamayan aralık varsa yordam o noktada durur (bkz. Açık noktalar 1); `last_ms` ilerlemez, sonraki indirmede yeniden denenir.

Tekrar çalışması güvenlidir: UNIQUE kısıtları ikinci uygulamayı engeller, `last_ms` uygulanmış olayları aralığın dışında bırakır.

## 8. Şema göçleri

- drift `schemaVersion` = `PRAGMA user_version`; `meta.schema_version` aynı değeri taşır, açılışta karşılaştırılır (uyuşmazlık → yazma yapılmaz, hata ekranı).
- Göç `MigrationStrategy.onUpgrade` + `stepByStep` ile, sürüm başına bir adım, tek işlem içinde. Göçten önce `VACUUM INTO` ile yedek dosya alınır; başarılı açılıştan sonra silinir.
- Her sürümün şeması `drift_dev schema dump` ile `app/drift_schemas/` altına konur; her göç için `SchemaVerifier` testi: eski sürüm veritabanı + örnek veri → yeni sürüm; şema eşleşir ve değişmezler (§5) tutar.
- Göç asla satır silmez; `cash_ledger` ve `trades` satırları göçten önce ve sonra aynıdır (T-16).
- Cihazda daha yeni bir şema varsa (eski uygulama sürümü) veritabanı açılmaz, kullanıcıya güncelleme istenir.

## 9. Faz 5 test listesi

Konum `app/test/data/`; değişmez denetimi (§5) her testin sonunda çalışır.

| # | Test | Beklenen |
| --- | --- | --- |
| T-01 | `trade_exception_mid_transaction_rolls_back` | 8. adımdan sonra hata fırlatılır; `trades`, `cash_ledger`, `positions` değişmez |
| T-02 | `killed_process_mid_trade_keeps_invariants` | Ayrı süreç döngüde işlem yazarken öldürülür (SIGKILL); yeniden açılışta I-1…I-10 tutar, son işlem ya tam vardır ya yoktur |
| T-03 | `buy_writes_trade_ledger_position_consistently` | FR-04 örneği: 100.000,00 TL, 10 × 42,10 → nakit 9.957.858 kuruş, adet 10, maliyet 42.142 |
| T-04 | `duplicate_client_order_id_applies_once` | Aynı kimlikle iki gönderim → tek `trades` satırı, ikinci çağrı ilk işlemi döner |
| T-05 | `commission_rounding_boundaries` | brüt 42.500 → 43 (0,425 → 0,43); 42.400 → 42 (0,424 → 0,42); 500 → 1; 499 → 0; 1 → 0 |
| T-06 | `fund_units_floor_and_zero_rejected` | 100,00 TL @ `nav_e4` 30.000 → 33.333.333 mikro-pay; birimi 0'a düşen tutar reddedilir |
| T-07 | `insufficient_cash_rejected` | Nakit < brüt + komisyon → `insufficient_cash`, hiçbir satır yazılmaz; doğrudan SQL ile eksi bakiye `CHECK` ile reddedilir |
| T-08 | `oversell_rejected` | Eldekinden fazla SAT → `insufficient_qty`; doğrudan SQL ile `qty < 0` reddedilir |
| T-09 | `retroactive_stop_loss_applied_once` | Kapalıyken tetik; açılış yordamı iki kez çalışır → tek satış, tetik tick'inin fiyatından, `status = 'triggered'` |
| T-10 | `dividend_applied_once_with_qty_at_ex` | Yordam iki kez → tek ödeme; ex anında alınan hisse hak kazanmaz |
| T-11 | `ledger_and_trades_reject_update_delete` | `UPDATE`/`DELETE` → `*_append_only` hatası |
| T-12 | `events_applied_in_time_order` | Zarar kes ex'ten önce tetiklenirse temettü ödenmez; sonra ise ödenir; geri giden zaman `ledger_time_backwards` ile reddedilir |
| T-13 | `ledger_balance_mismatch_rejected` | Yanlış `balance_after_kurus` → `ledger_balance_mismatch` |
| T-14 | `fund_round_trip_never_gains` | Rastgele tutar ve NAV: aynı NAV'da al-sat geliri ≤ ödenen tutar |
| T-15 | `overflow_uses_bigint_or_rejects` | Çok büyük fon payı × NAV doğru hesaplanır ya da reddedilir, sessiz taşma yok |
| T-16 | `migration_vN_to_vN+1_preserves_ledger` | Her göç için; `SchemaVerifier` + defter ve işlemler aynı |
| T-17 | `random_operation_sequences_keep_invariants` | Tohumlu rastgele AL/SAT/zarar kes/temettü/hata dizileri (≥ 1.000 adım); her adımdan sonra I-1…I-10 |
| T-18 | `stop_order_transition_rules` | `triggered`/`cancelled` emir yeniden `active` olamaz; tetik fiyatı değiştirilemez |
| T-19 | `rounding_vectors_match_engine` | Ortak test vektörü dosyası Dart ve Python'da aynı sonucu verir (ADR-0005) |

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
  version        bigint  not null check (version >= 1),     -- optimistic concurrency
  payload        jsonb   not null check (octet_length(payload::text) <= 1048576),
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

**Eşitleme:** yükleme `update … set payload = ?, version = version + 1 where user_id = auth.uid() and version = ?`; 0 satır → çakışma (başka cihaz yazmış), kullanıcıya sorulur (Açık noktalar 3).

| Buluta gider (`payload`) | Cihazdan çıkmaz |
| --- | --- |
| `meta` (`install_id` hariç), `cash_ledger`, `trades`, `positions`, `stop_orders`, `dividend_payouts`, `progress`, `lesson_progress`, `schema_version` | `settings`, `install_id`, indirilen fiyat dosyaları, cihaz bilgisi, konum, iletişim bilgisi; `profiles`'ta takma ad dışında kişisel veri yok (NFR-07) |

Geri yüklemede `payload` boş bir veritabanına tek işlemde yazılır ve §5 denetimi geçmezse geri alınır. RLS testleri yerel Supabase CLI ile: A kullanıcısı B'nin satırını okuyamaz, yazamaz; `anon` rolü hiçbir satırı göremez. Lig gelince işlemlerin sunucuda doğrulanması ayrı ADR'dir.

## Açık noktalar

Taslakta seçildi; Faz 5 planı onayında kesinleşir.

1. **Uzun kapalılıkta zarar kes (gereksinimler açık soru 9):** tick dosyaları yalnızca son 2 günü kapsar. Öneri: tick yoksa en ince mevcut mum (1 dk → 1 sa → 1 gün) kullanılır; tetik = `low ≤ tetik` olan ilk kova; fiyat = kova açılışı tetiğin altındaysa açılış, değilse tetik fiyatı. Temettü kayıtları `corporate.json`'da 30 gün durur (`EVENTS_KEEP_MS`); 30 günden uzun kapalılıkta kaçan temettü kaybolur.
2. **Veri penceresinin dışında işlem:** `now`'ı kapsayan tick yoksa AL/SAT kapalıdır (`no_price`); FR-17'deki "işlem çalışır" yalnızca indirilmiş pencere içinde geçerlidir.
3. **Eşitleme çakışması:** sürüm uyuşmazlığında "bu cihaz / bulut" seçimi kullanıcıya bırakıldı; brief "son yazan kazanır" diyor.
4. **Maliyet yöntemi:** ortalama maliyet, alış komisyonu maliyete dahil; satışta orantılı düşülür.
5. **Fon işlem fiyatı:** `day_ms ≤ now` olan son NAV'dan (bilinen fiyat). Fonlara zarar kes yok.
6. **Zarar kes adedi:** tetik anında eldeki adetten fazlaysa eldeki kadar satılır; elde yoksa `void`.
7. **`BEGIN IMMEDIATE`:** drift'in `transaction()` çağrısı varsayılan `BEGIN` kullanır; tek yazıcı bağlantı olduğu için eşdeğerdir. Faz 5'te doğrulanır.
8. **ADR-0005 formülü:** ADR'deki `tutar_kuruş × 10⁴ × 10⁶ / nav_e4` kuruşu TL gibi sayar (100 kat fazla pay verir). Doğrusu `amount_kurus × 10⁸ / nav_e4` (§2); ADR düzeltilmeli.
