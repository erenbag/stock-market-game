# Faz 6: Haber ve eğitim — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Durum: Onaylandı (kullanıcı, 2026-12-23).** Faz 5 ve [Faz 6a haber modeli](2026-12-23-faz-6a-haber-modeli.md) (PR 1) birleşmiş olmalıdır. Görev 7 (Figma) ile Görev 8-10 (ders metinleri) ayrı onay kapısıdır.

**Goal:** Oyuncu haberleri okur, 1-3. seviye derslerini tamamlar, şartları sağlayınca seviye atlar; ofisi değişir ve yeni araçlar (zarar kes, sektör fonu, mum grafiği, göstergeler, değer tablosu) açılır.

**Architecture:**
- `domain/` saf Dart'tır: haber akışı, günlük portföy geçmişi, seviye kuralı, gösterge ve oran hesabı. Veritabanı, saat ve ekran metni bilmez.
- İlerleme aynı SQLite defterindedir (şema v2). Portföy geçmişi saklanmaz; işlemler, günlük mumlar ve NAV'lardan yeniden kurulur.
- Ders kataloğu (kimlik, seviye, tetik) Dart'ta, ders metni dil başına JSON'dadır. Haber metni ARB'dedir.
- Haber modeli Faz 6a'da ayrı değişir; bu planda motor işi yoktur. `schema_version` 1 kalır, piyasa sıfırlanmaz.
- Seviye şartları kodda değil `config/levels.json`'dadır; yeni şart türü eklenebilir.

**Tech Stack:** Flutter 3.50.3, Dart 3.14, drift 2.36 (mevcut). Yeni paket yok.

**Spec:** `docs/tasarim.md` (esas); `docs/plan.md` > Faz 6; `docs/gereksinimler.md` FR-09…FR-12, NFR-10; `docs/veri-modeli.md`; `docs/guvenlik.md`; ADR-0005, 0006, 0007. Issue'lar: #38-#42, #20, #72, #73 (bir kısmı).

## Kapsam

- **Kapsam dışı:** ofis nesnelerine etkileşim (#76) ve grafikte dokunarak inceleme (#75) fikir olarak kalır. "Sen yokken" özeti, ilk tur, hesap ve eşitleme Faz 7'dedir. MACD ve 4-5. seviye 2. aşamadadır.
- **#72:** kalan kısmı (doğrulama ve ayrıştırmanın arayüz iş parçacığında çalışması) Görev 15'tedir. Dikey ekran testi ve `synced` bilgisinin gösterilmesi Faz 5'te yapıldı.
- **#73:** yalnız grafiği ilgilendiren iki madde (tick başına seri kurma, kesikli çizgi) Görev 14'e girer; kalanlar backlog'da kalır.

## Global Constraints

- Uygulama fiyat üretmez. Ortalama, RSI, F/K ve PD/DD yayımlanmış değerlerden hesaplanan göstergedir; hiçbir işlem onlardan gerçekleşmez.
- Para `int` kuruş, ara çarpım `BigInt`, yuvarlama yarım yukarı (ADR-0005). `double` yalnız RSI'da ve çizimdedir.
- "Şimdi" = `ServerClock.nowMs()`. `time_ms`, `announce_ms`, `ex_ms`, `day_ms` değeri "şimdi"den büyük kayıt hiçbir ekranda, sayaçta ya da okunmamış noktasında yer almaz.
- Piyasa günü 21:00 UTC'de (Türkiye 00:00) başlar.
- Ekran metni ARB'de (`tr` + `en`); ders metni `app/assets/lessons/tr/`. Alan ve veri katmanı kod döndürür, metin değil.
- Yatırım tavsiyesi, gerçek şirket ya da kurum adı, ödül ve şans öğesi yok. Uyarı ve ders olgu söyler, "al" ya da "sat" demez.
- Büyük ofis haberi erken, fiyatı ucuz vermez. Ders bitirmek para kazandırmaz.
- Defter tabloları yalnız eklenir; unvan geri alınmaz.
- Testler elle yazılmış değerlerle karşılaştırır; her görev RED çıktısıyla başlar. Testte gerçek ağ ve saat yok.
- Commit mesajları İngilizcedir.

## Review Focus

1. **Oyuncu haftalarca yoktur.** Kapalı geçen günler yeniden kurulur, seviye bir kez ve doğru günle yazılır; listenin kapsamı dışında kalan haberler için hata değil açıklama çıkar. → Görev 3, 6, 12.
2. **Faz 5 defteri olan telefon güncellenir.** Para, emir ve hareketler aynen kalır; etkin zarar kes çalışmaya devam eder. → Görev 1, 6.
3. **Cihaz saati ileri alınır.** Gelecek haber gösterilmez; seviye en çok yayımlanmış veri kadar (yaklaşık 12 saat) ilerleyebilir. → Görev 2, 6.
4. **Dosyada tanınmayan haber şablonu, şirket ya da tür vardır.** Genel metin çıkar, liste çökmez. → Görev 2, 12.
5. **Pop-up işlemin önüne geçer ya da üst üste çıkar.** Açık pencerenin üstüne pop-up gelmez; ekran başına en çok bir tane çıkar; "Şimdi değil" kalıcıdır. → Görev 11.

---

## Bugünkü durum ve bulgular

### Haber verisi (koddan okundu)

`news.json` satırı: `id, time_ms, kind, template_id, company_id, sector_id, params`. `kind` = `fundamental | major | long_term | rumor | rumor_confirmed | rumor_denied | sector`; takip haberinde ayrıca isteğe bağlı `follow_up_of` (ilk haberin `id`'si) vardır (Faz 6a). `params` yalnız `{"company": id}` ya da `{"sector": id}` taşır; ad `universe.json`'dan (şirket) ya da ARB'den (sektör) gelir. Dosyada son 30 gün ve yaklaşık 12 saatlik gelecek vardır. Uygulama bunu zaten ayrıştırır (`NewsItem`, `MarketSnapshot.news`), göstermez.

Bilanço ve temettü duyurusu `news.json`'da **yoktur**, `corporate.json`'dadır. Uygulama şimdilik yalnız `dividends` alanından `company_id`, `ex_ms`, `amount_per_share_kurus` okur; `earnings` ve `announce_ms` okunmaz. Haber akışı üç kaynağı birleştirir (Görev 2).

### F/K ve PD/DD için veri yeterli mi?

Evet, motor değişmez. Dosyada `net_income_kurus`, `book_value_per_share_kurus` ve `universe.json` > `shares_outstanding` vardır. Bilançolar 30 gün tutulduğundan her şirketin son 4 haftalık bilançosu hep dosyadadır.

- **F/K** = fiyat × hisse sayısı ÷ (son 4 bilançonun net kârı × 13).
- **PD/DD** = fiyat ÷ son bilançodaki hisse başına defter değeri.
- `eps_kurus` kullanılmaz: haftalık hisse başı kâr yaklaşık 2-33 kuruştur ve tam sayıya yuvarlanınca ucuz hissede büyük hata verir.

### Ölçüm: yeni haber modeliyle getiri dağılımı

Yöntem: Faz 6a modelinin denemesi, 60 tohum × 120 gün, saatlik kayıt, komisyon dahil; strateji başına 300 örnek (haberi izleyen iki kuralda 60; günde bir kez bakar). Ders ve yoğunlaşma şartı hesaba katılmadı, 3. seviye 2. seviyeyi beklemeden sayıldı; bu yüzden süreler alt sınırdır. Eski modelin aynı yöntemle değerleri parantezdedir.

| Oyuncu | 30 günlük getiri (%10 / ortanca / %90) | +%2, 3 gün: 30 / 60 günde ulaşan; ortanca | +%10, 7 gün: 30 / 60 günde ulaşan; ortanca |
| --- | --- | --- | --- |
| 5 hisse alıp bekleyen | −9,5 / +3,2 / +20,6 | %71 / %85; 13 gün (%73 / %84; 11) | %24 / %46; 69 gün (%23 / %48; 64) |
| Yarısı hisse, yarısı para piyasası fonu | −4,4 / +2,0 / +10,7 | %62 / %80; 21 gün (%66 / %80; 18) | %6 / %23; 120 günde %50 (%5 / %25; 114) |
| Her gün rastgele hisse değiştiren | −10,2 / +2,0 / +17,6 | %66 / %79; 17 gün (%73 / %84; 16) | %17 / %39; 94 gün (%19 / %44; 74) |
| Söylentiyi izleyip 3 gün tutan | −9,9 / +2,4 / +22,6 | %67 / %80; 17 gün (%73 / %87; 14) | %25 / %45; 74 gün (%13 / %55; 57) |
| İyi haberi izleyip 3 gün tutan | −11,2 / +5,7 / +17,4 | %70 / %80; 19 gün (%100 / %100; 6) | %20 / %45; 74 gün (%90 / %100; 20) |

Sonuçlar:

1. **Seviye rakamları aynı kalır.** Sıradan oyuncularda süreler birkaç gün uzadı; haber kestirmesi kapandı. Fark 60'lık örneklerde (son iki satır) şans payı içindedir. Oran yetersiz bulunursa yalnız `config/levels.json` değişir.
2. Haberin çıktığı saatten sonra alan için fiyat yazı tura gibidir: 1, 3 ve 7 gün sonra haberin yönünde olma oranı %50-51.
3. "10'da 7" artık tam doğrudur: söylentilerin 10'da 7'si doğrulanır. Yine de söylenti almak ortalamada kazandırmaz, çünkü fiyat bu olasılığı anında içerir.
4. F/K değerlerinin %90'ı 10,1-15,6, PD/DD'ninki 1,34-2,06 arasındadır. Bütün şirketler aynı orandan üretildiği için farklar sektörden değil, fiyatın değerden sapmasından ve bilanço gürültüsünden gelir. Tablo öğretmeye yeter.

## Alan denetimi: Faz 5 ve Faz 7 ile karşılaştırma

| Konu | Bulgu | Plandaki çözüm |
| --- | --- | --- |
| Portföy geçmişi | Defterde değer geçmişi yok | Her piyasa gününün kapanışı `trades`, `cash_ledger`, `candles/1d` (kırpılmaz) ve `funds.json` (kırpılmaz) ile yeniden kurulur; tablo eklenmez |
| Süre ölçüsü | Cihaz saati değiştirilebilir | Gün, imleç (`market_cursor.applied_ms`) günün son tick'ini geçince sayılır. İmleç yayımlanmış veriyi geçemez ve geri gitmez |
| Uzun yokluk | Kapalıyken geçen günler sayılmalı mı? | Sayılır: zarar kes ve temettü de kapalıyken işler. Oyuncuyu her gün açmaya zorlamaz (Karar 1) |
| Gün sınırı | Fon NAV'ı tam 21:00 UTC'de, günlük kapanış ondan 10 sn önce | Kapanış anı günün son tick'idir; fon o anda bilinen NAV ile değerlenir. Portföy ekranı da o anda aynı toplamı gösterirdi |
| Zarar kes kilidi | Faz 5'te herkese açık; tasarımda 2. seviyede | Etkin emirler çalışır ve iptal edilebilir; yenisi 2. seviyeye kadar konamaz |
| Sektör fonu kilidi | Faz 5'te herkese açık | Eldeki pay tutulur ve satılabilir, bekleyen emir gerçekleşir; yeni alım 2. seviyede |
| Temettü | Tasarımda 2. seviyede "açılır"; FR-12 kilitli sayar; Faz 5 herkese öder | Para her seviyede ödenir; 2. seviyede açılan şey dersidir (Karar 3) |
| Sinyal tanımı | `gereksinimler.md` açık soru 10 | Sinyal = söylenti (`kind = rumor`); tuttuğu = `rumor_confirmed` geldiği (Karar 4) |
| Haberi kaçırma | Bildirim yok, oyuncu günde birkaç kez bakar | Kaçıran zarar etmez (Faz 6a ölçümü); uzun vadeli haber 21 gün listede kalır |
| Zarar kes ve büyük haber | Fiyat bir tick'te %10-20 oynayabilir; çevrimiçi satış tetiğin ortalama %0,7 altından olur. 2 günden uzun yoklukta mum kuralı `min(açılış, tetik)` yalnız %0,2 alttan satar: uygulamayı kapalı tutmak daha iyi fiyat verir | Tam mumda `min(açılış, tetik, kapanış)` (Görev 18); pencereye tek cümle ve ders 2, 12'de anlatım (Görev 9, 13) |
| Bulmaca (2. aşama) | Günde 20 × 100 TL = 2.000 TL, yani başlangıç parasının %2'si; seviye hedefini 1-2 günde doldurur | Bugün etkisi yok. Bulmaca gelince ödül, seviye ölçüsünden düşülmelidir; #20'ye not |
| Lig (#21) | Lig bakiyesi ayrıdır; seviye kilitleri ligde geçerli mi belli değil | Seviye yalnız ana defterden ölçülür; soru #21'e yazılır |
| Eşitleme çakışması (Faz 7) | "Bu cihaz / bulut" seçiminde eski kopya seçilirse unvan geri alınır | Faz 7'ye kural: seviye ve ders kayıtlarında iki kopyanın birleşimi alınır |
| "Sen yokken" (Faz 7) | Yoklukta atlanan seviye özetlenmeli | `level_events.attained_ms` bunu taşır |
| Gösterge ve model | Faz 6a'da fiyatın geri çekilen kısmı neredeyse kalmaz; RSI, ortalama ve F/K kuralları denemede bekleyenden anlamlı biçimde iyi değildir | Dersler göstergeyi "ne oldu"yu anlatan araç olarak öğretir, kazanç sözü vermez; 3. seviye derslerinde "Unutma" notu |
| Piyasa sıfırlama | `genesis --force` günlük mumları değiştirir, geçmiş yanlış hesaplanır | Faz 5'teki "manifest'e piyasa kimliği" işi Faz 7'den önce şart; bu fazda çözülmez |

---

## Seviye kuralı

Seviye N'ye geçiş için ikisi de gerekir:

1. **Portföy:** arka arkaya `hold_days` piyasa günü kapanışında toplam değer ≥ başlangıç parası × (1 + hedef) **ve** en büyük tek hissenin değeri ≤ toplamın %50'si (`max_stock_share`; Faz 5'teki uyarının ölçüsüyle aynı hesap). Fon tek hisse sayılmaz.
2. **Ders:** bulunduğu seviyenin bütün dersleri tamam (Karar 2).

Ayrıntılar:

- Şartı bozan tek kapanış sayacı sıfırlar. Fiyatı bilinmeyen gün ne sayılır ne sıfırlar.
- Portföy şartı bir kez sağlandıysa ders beklenirken kaybolmaz.
- Kazanma anı = son gerekli kapanış ile o seviyenin son dersinin zamanından geç olanı. 2. seviyenin günleri defterin açılışından sayılır. 3. seviyenin günleri bu andan **sonraki** kapanışlardan sayılır; uzun yokluktan sonra iki seviye birden atlanmaz.
- Değerlendirme yalnız ileri gider; değer sonra düşerse seviye kalır.

Şartlar `config/levels.json`'dadır (geçici rakamlar, #20):

```json
{"levels": [
  {"level": 2, "conditions": [
    {"type": "portfolio_hold", "target_return": 0.02, "hold_days": 3, "max_stock_share": 0.5},
    {"type": "lessons_done"}]},
  {"level": 3, "conditions": [
    {"type": "portfolio_hold", "target_return": 0.10, "hold_days": 7, "max_stock_share": 0.5},
    {"type": "lessons_done"}]}
]}
```

- **Rakam değiştirmek:** dosya düzenlenir, `sync_config.py` çalışır; kod değişmez.
- **Şart eklemek ya da çıkarmak:** var olan türler listeye yazılır ya da silinir. Yeni bir tür (örnek: "en az 3 sektör") tek bir Dart sınıfı, denetleyicideki tür listesi, bir ARB metni ve test ister. `switch` tür listesini eksiksiz ister; unutulan yer derlenmez.
- Bütün şartlar birlikte sağlanmalıdır. Ayrı dosya olduğu için motor ve `GameConfig` değişmez.
- Rakam değişince kazanılmış unvanlar kalır; henüz kazanılmamış seviye yeni rakamlarla baştan değerlendirilir.

Gerekçe yukarıdaki tablodur: 2. seviye çoğu oyuncuya 1-3 haftada gelir, 3. seviye 1-3 ay sürer. 5 hisse alıp bekleyenlerin %10'u 120 günde bile +%2'ye 3 gün ulaşamaz; hedefi büyütmek bu payı artırır.

## Veri modeli: şema v2

`progress(level)`, `lesson_progress(lesson_id, completed_ms)` ve `settings(key, value)` v1'de vardır ve kullanılmaz; aynen kalırlar. Eklenenler:

```sql
CREATE TABLE level_events (            -- one row per title earned
  level       INTEGER PRIMARY KEY CHECK (level >= 2),
  attained_ms INTEGER NOT NULL         -- market time
) STRICT AS LevelEventRow;
CREATE TABLE lesson_popups (           -- shown once, opened or skipped
  lesson_id TEXT    PRIMARY KEY,
  seen_ms   INTEGER NOT NULL
) STRICT AS LessonPopupRow;

CREATE TRIGGER level_events_in_order BEFORE INSERT ON level_events
WHEN NEW.level IS NOT (SELECT level + 1 FROM progress WHERE id = 1)
BEGIN SELECT RAISE(ABORT, 'level_order'); END;
CREATE TRIGGER progress_transition BEFORE UPDATE ON progress
WHEN NEW.id IS NOT OLD.id OR NEW.level IS NOT OLD.level + 1
  OR NOT EXISTS (SELECT 1 FROM level_events e WHERE e.level = NEW.level)
BEGIN SELECT RAISE(ABORT, 'level_transition'); END;
-- progress_no_delete ('progress_no_delete');
-- level_events_no_update / _no_delete ('levels_append_only');
-- lesson_progress_no_update / _no_delete ('lessons_append_only').
```

- **A-14:** `progress.level` = 1 + `level_events` satır sayısı; seviyeler 2'den başlayıp boşluksuz; `attained_ms` artan ve imleçten ileride değil; ders ve pop-up zamanları da imleçten ileride değil.
- **Yerel ayarlar (`settings`, eşitlenmez):** `news_seen_ms`, `news_seen_ms:<şirket>`, `level_shown`.
- **Zaman:** `completed_ms`, `seen_ms` = yazıldığı andaki `market_cursor.applied_ms`. Cihaz saatinden etkilenmez.
- **Faz 7 için:** `level_events` ve `lesson_popups` buluta giden tablolara eklenir. Geri yükleme `progress`'i 1'den başlatıp olayları sırayla yazar (tetikleyiciler hazır seviyeyi kabul etmez). Yedeğin `schema_version`'ı 1 ya da 2 olabilir.

## Haber metinleri

Anahtar kuralı: `template_id` → `news` + PascalCase. Türkçe metin `engine/market_engine/news_templates_v2.json` > `text_tr` ile birebir aynıdır (test Görev 12). 32 şablon vardır; yeni 12'sinin metni Faz 6a planındadır.

| `template_id` | ARB anahtarı | Tür |
| --- | --- | --- |
| `contract_win`, `new_product`, `cost_cut`, `export_deal` | `newsContractWin`, `newsNewProduct`, `newsCostCut`, `newsExportDeal` | fundamental, olumlu |
| `factory_fire`, `lawsuit_lost`, `recall`, `supplier_problem` | `newsFactoryFire`, `newsLawsuitLost`, `newsRecall`, `newsSupplierProblem` | fundamental, olumsuz |
| `rumor_takeover`, `rumor_big_order`, `rumor_new_invention`, `rumor_record_sales` | `newsRumorTakeover`, `newsRumorBigOrder`, `newsRumorNewInvention`, `newsRumorRecordSales` | rumor, olumlu |
| `rumor_ceo_leaving`, `rumor_debt_trouble`, `rumor_factory_stop`, `rumor_lost_client` | `newsRumorCeoLeaving`, `newsRumorDebtTrouble`, `newsRumorFactoryStop`, `newsRumorLostClient` | rumor, olumsuz |
| `sector_boom`, `sector_support`, `sector_slump`, `sector_rule` | `newsSectorBoom`, `newsSectorSupport`, `newsSectorSlump`, `newsSectorRule` | sector |
| `accounting_scandal`, `license_revoked`, `merger_offer`, `breakthrough` | `newsAccountingScandal`, `newsLicenseRevoked`, `newsMergerOffer`, `newsBreakthrough` | major |
| `new_factory`, `research_program`, `strong_rival`, `aging_products` | `newsNewFactory`, `newsResearchProgram`, `newsStrongRival`, `newsAgingProducts` | long_term |
| `rumor_confirmed_company`, `rumor_confirmed_documents` | `newsRumorConfirmedCompany`, `newsRumorConfirmedDocuments` | rumor_confirmed |
| `rumor_denied_company`, `rumor_denied_source` | `newsRumorDeniedCompany`, `newsRumorDeniedSource` | rumor_denied |

- **Uygulamanın kurduğu satırlar:** `newsEarnings` ("{company} bilançosunu açıkladı: haftalık net kâr {amount}."), `newsEarningsCompared` (aynısı + ", geçen haftaya göre {change}"), `newsDividend` ("{company} hisse başına {amount} temettü dağıtacak. Hak kazanmak için hisseyi {time} öncesinde almış olmak gerekir.").
- **Tanınmayan şablon:** şirket varsa `newsUnknownCompany` ("{company} hakkında yeni bir haber var."), sektör varsa `newsUnknownSector`, hiçbiri yoksa `newsUnknown` ("Piyasada yeni bir haber var."). Tanınmayan şirket kimliği ad yerine kimliğiyle yazılır.
- **Haberden önceki hareket:** bazı haberler az önce hafifçe sızar, aynı boyda sahte hareketler de vardır. Metinler bunu **ipucu** diye anlatır, işaret diye değil; uygulama "sızıntı" etiketi, uyarısı ya da süzgeci göstermez.
- **Etiket:** Açıklama (`fundamental`), Büyük haber, Uzun vadeli, Söylenti, Doğrulandı, Yalanlandı, Sektör, Bilanço, Temettü; tanınmayan türde "Haber". Yön oku ya da "olumlu/olumsuz" etiketi yoktur; yorum oyuncunundur.
- **Takip haberi:** altında ilk söylentinin metni ve saati küçük yazıyla durur. Söylentinin kendi satırında, takip haberi görünür olunca "Sonradan doğrulandı" ya da "Sonradan yalanlandı" yazar; öncesinde sonucun beklendiği söylenmez. Eşleşme `follow_up_of` ile yapılır; ilk haber listede yoksa takip haberi tek başına durur.
- **Ne kadar geriye:** 7 gün; `long_term` 21 gün (Faz 6a Karar 3). Dosyadaki daha eski kayıtlar gösterilmez.
- **0 kuruşluk temettü:** akışa girmez. Motor artık üretmez, ama eski dosyalarda 400 güne kadar durur ve oyuncuya bir şey ödemez.
- **Okunmamış:** Haber sekmesinde ve hisse ekranındaki Haber düğmesinde nokta. Görünür bir haberin zamanı o listenin son görülme anından sonraysa yanar. Hisse listesi için `max(news_seen_ms, news_seen_ms:<şirket>)` geçerlidir. Hiç kayıt yoksa sınır `meta.created_ms − 24 saat`tir. Sayı gösterilmez.
- **Hisse ekranının listesi:** şirketin kendi haberleri ve sektörünün haberleri.

## Dersler

**Yazım:** metinler Görev 8-10'da yazılır; ayrı bir inceleme ajanı doğruluk, sade dil ve tavsiye içermeme açısından denetler; kullanıcı hepsini okuyup onaylar. Doğruluğu kesin olmayan gerçek hayat bilgisi (vergi oranı, takas süresi gibi) sayı verilmeden yazılır.

**Dosya** `app/assets/lessons/tr/<id>.json`:

```json
{
  "id": "komisyon",
  "title": "Komisyon",
  "popup": "Her alımda ve satımda küçük bir ücret ödersin.",
  "body": ["…", "…"],
  "example": {"text": "…", "candles": [[4000, 4300, 3900, 4200]]},
  "task": {"question": "…", "options": ["…", "…", "…"], "answer": 0, "why": ["…", "…", "…"]},
  "real_life": "…"
}
```

- `candles` isteğe bağlıdır (`[o, h, l, c]`, kuruş); elle yazılmış çizim örneğidir, piyasa fiyatı değildir ve ekranda "Örnek" yazar.
- Mini görev tek türdür: 3 seçenekli, çoğu küçük bir hesap. Yanlışta o seçeneğin açıklaması çıkar ve yeniden denenir; ceza ve ödül yok. Ders doğru yanıtla tamamlanır.
- Bütün dersler her seviyede okunabilir; kilit yalnız araçlardadır.

**Katalog** (`lessonCatalog`, bu sırayla; 17 ders). "Not" = "Unutma: gerçek hayatta" zorunlu.

| # | `id` | Sv. | Pop-up tetiği | Örnek ve mini görev (doğru yanıt) | Not |
| --- | --- | --- | --- | --- | --- |
| 1 | `al-sat` | 1 | Hisse ekranı ilk kez açılır | 10 × 42,10 = 421,00 + 0,42. Görev: 5 × 20,00 alırsan nakitten ne çıkar? (100,10) | Seans saatleri, takas süresi, günlük fiyat sınırı |
| 2 | `emir-turleri` | 1 | İlk fon emri verilir | Piyasa emri, fon emri, zarar kes. Görev: zarar kes 40,00; fiyat 41,00'den birden 39,50'ye iner; hangi fiyattan satılır? (39,50) | Limit emri vardır, oyunda yoktur |
| 3 | `komisyon` | 1 | İlk hisse işlemi biter | 10.000 TL'lik al ve sat = 10 + 10 TL. Görev: 10.000 TL'lik 10 işlem? (100 TL) | Oran kuruma göre değişir; vergi olabilir |
| 4 | `parayi-bolmek` | 1 | "Emin misin?" uyarısından sonra | Tek hisse %50 düşerse 100.000 → 50.000; beşe bölünmüşse 90.000. Görev: 4 eşit parçadan biri %20 düşer, portföy? (%5) | — |
| 5 | `fon-ve-risk` | 1 | Fon listesi ilk kez açılır | Kumbara 1/7, Denge 3/7, sektör fonları 4-6/7. Görev: hangisi en çok dalgalanır? (6/7) | Para piyasası fonu da değer kaybedebilir; yönetim ücreti vardır |
| 6 | `mum-grafikleri` | 2 | Mum grafiği ilk kez açılır | Mum 40/43/39/42. Görev: açılış 40, kapanış 38 → (düşüş mumu) | — |
| 7 | `trend` | 2 | — | Yükselen dipler çizimi. Görev: hangi dizi yükselen trenddir? (40, 43, 41, 45, 43, 47) | Trend geleceği söylemez |
| 8 | `destek-direnc` | 2 | — | 38'den üç kez dönen fiyat. Görev: 38'e "destek" denir | Destek söz değildir, kırılabilir |
| 9 | `haber` | 2 | Haber sekmesi ilk kez açılır | Etkinin çoğu haber anında gelir; sonrası iki yöne de gidebilir; uzun vadeli haber haftalarca sürer. Örnek: 50,00 → haberle 53,00. Görev: haberden yarım saat sonra 53,00'ten alırsan haberin %6'sını kazanır mısın? (hayır, fiyat onu zaten içeriyor) | Gerçekte de haber fiyata saniyeler içinde girer; bilanço genellikle 3 ayda birdir, oyunda haftalık |
| 10 | `tuzak-soylenti` | 2 | Akışta ilk kez söylenti görünür | 10 söylentinin yaklaşık 7'si doğrulanır, 3'ü yalanlanır. 100,00'lük hisse söylentiyle 107,00 olur; doğrulanırsa 110,00, yalanlanırsa 100,00. Görev: 107,00'den alan 10 denemede ne kazanır? (7 × 3 − 3 × 7 = 0, üstüne komisyon öder) | Yalan haberle fiyat oynatmak suçtur. Haberden önceki küçük hareket ipucudur, işaret değil: çoğu rastlantıdır |
| 11 | `tuzak-ucuzladi` | 2 | Zarardaki hisseden yeniden alınır | %50 düşen 100 → 50. Görev: 100'e dönmek için kaç artmalı? (%100) | Gerçek şirketler batabilir, oyunda batmaz |
| 12 | `tuzak-zarari-buyutmek` | 2 | — | 10.000 TL'lik hissede %10 aşağıya zarar kes. Görev: kayıp yaklaşık? (1.000 TL) | Büyük haberde satış tetiğin çok altından olabilir |
| 13 | `temettu` | 2 | İlk temettü yatar | 10 adet × 0,85 = 8,50. Görev: fiyat 50,00, temettü 0,85; hak gününde beklenen fiyat? (49,15) | Genellikle yılda birdir, oyunda 4 haftada bir; vergi kesilir |
| 14 | `fk` | 3 | Değer tablosu ilk kez açılır | Fiyat 40,00, yıllık hisse başı kâr 3,12 → 12,82. Görev: 60 ve 5? (12) | Son 4 çeyrek kullanılır, oyunda son 4 hafta |
| 15 | `pd-dd` | 3 | — | 40,00 ÷ 24,00 = 1,67. Görev: 30 ve 20? (1,5) | Sektörden sektöre çok değişir |
| 16 | `ortalama-rsi` | 3 | Göstergeler ilk kez açılır | (40 + 42 + 44) ÷ 3 = 42. Görev: RSI 75 ne söyler? (son yükselişler düşüşlerden güçlü; ne olacağını söylemez) | Oyunda fiyat bir modelden gelir; gösterge gerçekte daha az tutabilir |
| 17 | `cesitlendirme` | 3 | — | 5 teknoloji hissesi tek sektör haberiyle birlikte düşer. Görev: hangisi daha çeşitli? (5 ayrı sektör) | Genel düşüşte hepsi birlikte düşebilir |

Tasarımdaki konu listesi (15 konu) eksiksizdir; "tuzaklar" üç kısa derse bölünmüştür.

## Araç kilitleri

| `Feature` | Seviye | Kilitliyken |
| --- | --- | --- |
| `stopLoss` | 2 | Portföy'deki hisse satırında "Zarar kes koy" yerine `Icons.lock_outline` ve "2. seviyede açılır"; dokununca seviye penceresi. Etkin emir varsa düğme bugünkü gibi çalışır (gör, iptal et) |
| `sectorFund` | 2 | Fon satırında kilit ve seviye; fon ekranı ve grafiği açılır, AL kapalı ve nedeni yazar, SAT çalışır |
| `candleChart` | 2 | Çizgi / Mum seçiminde "Mum" kilitli |
| `indicators` | 3 | "Göstergeler" düğmesi kilitli |
| `valuation` | 3 | Piyasa'daki "Değer" bölümü kilit açıklaması gösterir |

Hisse, `KMBR` (para piyasası) ve `DNGE` (karma) 1. seviyede açıktır (Karar 6). Kilit iki yerde denetlenir: ekranda ve `LedgerStore`'da (`TradeError.levelLocked`).

## Dosya yapısı

```
app/lib/domain/news_feed.dart           # visible feed, unread rule
app/lib/domain/day_closes.dart          # portfolio value at each market day close
config/levels.json                      # level conditions (temporary numbers)
app/lib/config/level_rules.g.dart       # generated by sync_config.py
app/lib/domain/level_rules.dart         # LevelCondition, check, Feature locks
app/lib/domain/lesson.dart              # Lesson, lessonCatalog, LessonTrigger
app/lib/domain/indicators.dart          # sma, rsi
app/lib/domain/valuation.dart           # F/K, PD/DD
app/lib/data/lesson_loader.dart         # asset -> Lesson, strict validation
app/lib/data/ledger/ledger_steps.dart   # generated by drift_dev schema steps
app/lib/data/ledger/progress_store.dart # levels, lessons, pop-ups, seen marks
app/lib/ui/news/{news_tab,news_row,stock_news_sheet,news_texts}.dart
app/lib/ui/education/{education_screen,lesson_screen,lesson_popup}.dart
app/lib/ui/level/{level_sheet,level_up_dialog,lock_note}.dart
app/lib/ui/stock/{candle_painter,indicator_panel}.dart
app/lib/ui/monitor/valuation_list.dart
app/assets/lessons/tr/*.json            # 17 files
app/assets/office/{small_office,big_office}.png (+ 2.0x, 3.0x)
```

---

## Görevler

| Dalga | Görevler | Neden birlikte yürür |
| --- | --- | --- |
| Ön koşul | Faz 6a, PR 1 | Yeni türler ve `news_templates_v2.json` olmadan Görev 2, 9 ve 12 başlamaz; canlı geçiş (PR 2) bu fazı bekletmez |
| A | 0 | Herkes üstüne kurar |
| B | 1, 2, 3, 4, 7, 15, 18 | Ayrı dosyalar: `data/ledger/`; `schema.dart` + haber; iki yeni alan dosyası; ders dosyaları; Figma; `market_repository.dart`; `market_events.dart` |
| C | 5 (2'den sonra), 6 (1, 3, 4'ten sonra), 8, 9, 10 (4'ten sonra, birbirine paralel) | Ders görevleri yalnız kendi JSON'larını yazar |
| D | 11 → 12 → 13 → 14 | **Sırayla:** hepsi ARB'ye, üretilen l10n'e ve ortak ekranlara dokunur |
| E | 16 → 17 | Cihaz ve kapanış |

`CLAUDE.md`'deki "Yapılıyor ≤ 2" sınırı pano içindir; B ve C dalgasında daha çok görev yürütmek kullanıcının onayına bağlıdır. Faz dalı: `worktree-phase-6-education`.

### Task 0: Belgeler ve seviye şartları (#20)

**Files:** Create `config/levels.json`, `app/lib/config/level_rules.g.dart` (üretilir), `app/lib/domain/level_condition.dart`; Modify `scripts/sync_config.py`, `docs/{veri-modeli,gereksinimler,tasarim-ekranlar}.md`, `docs/adr/0006-*.md`; Test `scripts/tests/test_sync_config.py`.

**Interfaces — Produces:**
```dart
// domain/level_condition.dart
sealed class LevelCondition { const LevelCondition(); }
class PortfolioHold extends LevelCondition { int targetBp; int holdDays; int maxStockBp; }
class LessonsDone extends LevelCondition {}        // all lessons of the level below
class LevelRule { int level; List<LevelCondition> conditions; }
// config/level_rules.g.dart
const List<LevelRule> levelRules;
```

- [ ] Başarısız testler (`sync_config`): yukarıdaki dosya → `PortfolioHold(targetBp: 200, holdDays: 3, maxStockBp: 5000)` ve `1000, 7, 5000`; bilinmeyen `type`, bilinmeyen ya da eksik alan, boş `conditions`, aynı türden iki şart, 2'den başlamayan ya da atlayan seviye çıkış 2 verir; hedef `0`, negatif, 10'dan büyük ve `0.00005`, gün `0`, `366` ve `2.5`, pay `0` ve `1.01` reddedilir; `--check` elle değiştirilmiş üretilen dosyayı yakalar. `target_return` 0.03 yapılınca yalnız üretilen dosya değişir.
- [ ] Uygula. Motor dosyaları ve `GameConfig` değişmez.
- [ ] Belgeler: şema v2 ve A-14 (`veri-modeli.md` §4, §5, §8, §10); FR-10'da sinyal = söylenti; FR-12'de ders şartı ve "temettü her seviyede ödenir"; ADR-0006'ya not: saat farkı sınırlanmaz, çünkü imleç yayımlanmış veriyi geçemez (#72).
- [ ] Doğrula: motor testleri + kapsama ≥ 96, ruff, `sync_config --check`. Commit: `feat(config): configurable level conditions and phase 6 data model`.

### Task 1: Şema v2 ve ilk gerçek göç (#40)

**Files:** Modify `data/ledger/{ledger.drift,ledger_database.dart,audit.dart}`, `ci.yml`; Create `ledger_steps.dart`, `drift_schemas/drift_schema_v2.json`; Test `test/data/ledger/{migration,schema,audit}_test.dart`.

**Interfaces — Produces:** `LedgerDatabase.schemaVersion == 2`; `migrateSchema` üretilen `stepByStep` adımını çağırır; `runAudit` A-14'ü de döndürür.

- [ ] Başarısız testler:
  - T-31: `SchemaVerifier` v1 → v2; `seedLedger` ile dolu v1 dosyası (etkin zarar kes ve bekleyen fon emri dahil) göç eder; v1 tablolarının içeriği aynı, `user_version` ve `meta.schema_version` 2, `level_events` boş, seviye 1, `runAudit` boş.
  - T-32: göç adımının ortasında hata → dosya v1 kalır, içerik aynı, `ledger.sqlite.backup-v1` durur; sonraki açılış göçü tamamlar.
  - T-33: göçten sonra denetim bulgu verirse yedek silinmez; temizse silinir (`veri-modeli.md` §8'deki "ilk v2 ile" maddesi).
  - T-34: `level_events`'e 1. seviyedeyken 3 yazmak `level_order`; olay yokken `progress` 2 yapmak, 2 → 1 ve 1 → 3 `level_transition`; silme, güncelleme ve `INSERT OR REPLACE` reddedilir.
  - A-14'ü bozan birer örnek yalnız `A-14` döndürür.
  - Mevcut `_NextLedger` testleri sürüm 3'e taşınır; v2'den v3'e aynı güvenceler sürer.
- [ ] Uygula. v1 dökümü değişmez. CI'ya `drift_dev schema steps` çıktısının güncel olduğu denetimi eklenir.
- [ ] Commit: `feat(app): ledger schema v2 for levels and lesson pop-ups`.

### Task 2: Haber akışı (#38)

**Files:** Create `domain/news_feed.dart`; Modify `data/schema.dart`, `domain/money.dart`, `test/support/hand_snapshot.dart` ve `Company` / `DividendRecord` / `Corporate` kuran diğer testler; Test `test/domain/news_feed_test.dart`, `test/data/schema_test.dart`, `test/domain/money_test.dart`.

**Interfaces — Produces:**
```dart
// schema.dart
class EarningsRecord { String companyId; int timeMs; int netIncomeKurus; int bookValuePerShareKurus; }
// Corporate.earnings (List<EarningsRecord>), DividendRecord.announceMs, Company.sharesOutstanding (> 0)
// news_feed.dart
enum FeedKind { fundamental, major, longTerm, rumor, rumorConfirmed, rumorDenied, sector,
  earnings, dividend, unknown }
class FeedItem { String id; int timeMs; FeedKind kind; String? templateId; String? companyId;
  String? sectorId; int? netIncomeKurus; int? previousNetIncomeKurus; int? amountPerShareKurus; int? exMs;
  FeedItem? about;        // the rumour this item confirms or denies, when still listed
  FeedKind? outcome; }    // on a rumour: rumorConfirmed / rumorDenied once that item is visible
// NewsItem.followUpOf (String?, optional field `follow_up_of`)
/// Newest first; nothing after [nowMs]; older than 7 days only for longTerm (21 days).
List<FeedItem> newsFeed(MarketSnapshot s, int nowMs, {String? companyId});
bool hasUnread(List<FeedItem> feed, {required int seenMs});
// money.dart
String formatMillionsTl(int kurus, String locale);   // one decimal, half away from zero
```
`net_income_kurus` negatif olabilir (`_int`), `book_value_per_share_kurus` olamaz (`_nonNegInt`). `sharesOutstanding` ve `announceMs` zorunlu alandır; yayımlanan dosyada ikisi de vardır.

- [ ] Başarısız testler (`nowMs` = 1.000.000.000.000):
  - `time_ms` = now görünür, now + 1 görünmez; gelecekteki bilanço ve `announce_ms`'i gelecekte olan temettü de görünmez. `announce_ms` geçmiş, `ex_ms` gelecekte olan temettü görünür.
  - 7 gün önceki `fundamental` görünür, 1 ms daha eskisi görünmez (temettü ve bilanço da). `long_term` için sınır 21 gündür.
  - Söylenti görünür, takip haberi 1 ms ileride → `outcome` `null`; o an gelince `rumorDenied` ve takipte `about` dolu. Aynısı `rumor_confirmed` için.
  - `follow_up_of` alanı yok, `null` ya da listede olmayan bir kimlik → `about` `null`, hata yok; metin değilse satır mevcut kuralla reddedilir.
  - Aynı anda iki kayıt: `id` artan sırada; sıra her çağrıda aynıdır.
  - Şirket süzgeci: BLKS için BLKS haberi ve `tech` sektör haberi gelir, `energy` gelmez.
  - İki bilanço 100 ve 120 → ikincide `previousNetIncomeKurus` 100; tek bilançoda `null`. Önceki bilanço 7 günlük listenin dışında kalsa da karşılaştırma dosyadan yapılır.
  - `kind: "merger"` → `FeedKind.unknown`, liste sürer.
  - `hasUnread`: en yeni 500, `seenMs` 500 → `false`; 499 → `true`; boş liste → `false`.
  - `formatMillionsTl(1482960000, 'tr')` → `'14,8'`; `(650000000, 'tr')` → `'6,5'`; `(-15000000, 'tr')` → `'-0,2'`.
- [ ] Uygula. Commit: `feat(app): news feed from news, earnings and dividend files`.

### Task 3: Günlük kapanışlar ve seviye kuralı (#40)

**Files:** Create `domain/day_closes.dart`, `domain/level_rules.dart`; Test `test/domain/{day_closes,level_rules}_test.dart`.

**Interfaces — Produces:**
```dart
class DayClose { int closeMs; int totalKurus; int topStockKurus; }
/// Completed market days whose close is in (afterMs, cursorMs], oldest first. A day with an
/// unknown price is left out. [cash] is (timeMs, balanceAfterKurus) in ledger order.
List<DayClose> dayCloses({required MarketSnapshot snapshot, required List<TradeRecord> trades,
    required List<(int, int)> cash, required int afterMs, required int cursorMs});

// LevelRule and LevelCondition come from Task 0; the switch over conditions is exhaustive.
class ConditionProgress { LevelCondition condition; int? metMs; int heldDays; }
class LevelCheck { List<ConditionProgress> conditions; int? attainedMs; }  // latest metMs, if all met
LevelCheck checkLevel(LevelRule rule, List<DayClose> days,
    {required int startingCashKurus, required int? lessonsDoneMs});

enum Feature { stopLoss, sectorFund, candleChart, indicators, valuation }
int requiredLevel(Feature f);
bool fundLocked(String kind, int level);   // kind of universe.json
```
Kapanış anı = gün sonu − `manifest.tickSeconds`. Hisse fiyatı `candles1d`'deki o günün `c` değeridir, fon `MarketPlayback.navAt(fund, closeMs)`. Oranlar `BigInt` çarpımıyla karşılaştırılır, yuvarlanmış yüzdeyle değil.

- [ ] Başarısız testler, `dayCloses`:
  - 10 × 42,10 alım (nakit 9.957.858), gün kapanışı 4.500 → toplam `10002858`, en büyük hisse `45000`.
  - İmleç kapanıştan 10 sn önce → gün yok; tam kapanış tick'inde → gün var.
  - Kapanış anındaki işlem o güne, 21:00:00'daki fon gerçekleşmesi ertesi güne girer.
  - Alım 2. günde → 1. günün toplamı yalnız nakit. Satılan hisse sonraki günlerde yok.
  - Elde olan hissenin günlük mumu yok → o gün listede yok, sonraki gün var.
  - 40 günlük yokluk → 40 kapanış.
- [ ] Başarısız testler, `checkLevel` (kurallar testte elle kurulur; başlangıç 10.000.000; 200 bp, 3 gün, %50). `portfolioMetMs` = `PortfolioHold` şartının `metMs`'i:
  - Toplamlar 10.199.999, 10.200.000, 10.250.000, 10.300.000 → 4. günde sağlanır; ilk üç günle `heldDays` 2, `portfolioMetMs` `null`.
  - 3 iyi gün, sonra düşüş → sağlanmış kalır. 2 iyi, 1 kötü, 2 iyi → `heldDays` 2.
  - Toplam 10.200.000 ve en büyük hisse 5.100.000 → sayılır; 5.100.001 → sayılmaz.
  - Dersler 3. günden sonra biterse `attainedMs` ders anıdır; `lessonsDoneMs` `null` → `attainedMs` `null`, `portfolioMetMs` dolu.
  - Yalnız `LessonsDone` içeren kural portföye bakmadan geçer; yalnız `PortfolioHold` içeren kural derse bakmaz.
  - `requiredLevel`: 2, 2, 2, 3, 3. `fundLocked('sector', 1)` doğru; `('money_market', 1)`, `('balanced', 1)`, `('sector', 2)` yanlış.
- [ ] Uygula. Commit: `feat(app): level rules on rebuilt daily portfolio closes`.

### Task 4: Ders kataloğu, yükleyici, doğrulama (#39)

**Files:** Create `domain/lesson.dart`, `data/lesson_loader.dart`, `assets/lessons/tr/komisyon.json` (ilk örnek), `test/content/lessons_test.dart`; Modify `pubspec.yaml` (`assets/lessons/tr/`); Test `test/data/lesson_loader_test.dart`.

**Interfaces — Produces:**
```dart
enum LessonTrigger { stockScreen, fundOrderPlaced, firstTrade, concentrationWarning, fundList,
  candleChart, newsTab, rumorSeen, boughtLoser, dividendPaid, valuationTable, indicators }
class LessonInfo { String id; int level; LessonTrigger? trigger; bool needsRealLife; }
const List<LessonInfo> lessonCatalog;   // 17 rows, order of the table above
class LessonTask { String question; List<String> options; int answer; List<String> why; }
class Lesson { String id; String title; String popup; List<String> body; String exampleText;
  List<Candle> exampleCandles; LessonTask task; String? realLife; }
Lesson parseLesson(Object? json, LessonInfo info);          // throws LessonFormatException
class LessonLoader { LessonLoader(AssetBundle bundle);
  Future<Lesson> load(LessonInfo info, String languageCode); }  // missing language -> tr
```

- [ ] Başarısız testler:
  - Doğrulama reddeder: dosya kimliği katalogla farklı; `answer` 3; 2 seçenek; `why` sayısı farklı; `body` 1 ya da 5 paragraf; paragraf 281 karakter; başlık 41; `popup` 161; `needsRealLife` iken `real_life` yok ya da boş; bilinmeyen alan; `low > open` olan mum.
  - `en` istenir, dosya yok → `tr` gelir. `tr` da bozuksa istisna çıkar (ekran hata durumu gösterir, uygulama çökmez).
  - Katalog: 17 kimlik benzersiz; seviyelere göre 5, 8, 4; bir tetik en çok bir derste.
  - İçerik taraması: her metinde yasak kalıplar yok (`almalısın`, `satmalısın`, `kesin kazan`, `garanti`, `öneriyoruz`, `tavsiye ederiz`). "Binde 1" geçen dersler varken `GameConfig.commissionPpm` 1000 değilse test hangi derslerin güncelleneceğini yazar.
- [ ] "Bütün katalog dosyaları var" testi Görev 10 bitene kadar eksik kimlikleri açık bir listede tutar; liste Görev 10'da boşalır ve silinir.
- [ ] Commit: `feat(app): lesson catalogue, loader and content checks`.

### Task 5: Göstergeler ve oranlar (#42)

**Files:** Create `domain/indicators.dart`, `domain/valuation.dart`; Test aynı adlarla `test/domain/`. **Bağımlı:** Görev 2.

**Interfaces — Produces:**
```dart
const int smaPeriod = 20, rsiPeriod = 14;
List<int?> sma(List<int> closes, int period);        // half up; null for the first period - 1
List<double?> rsi(List<int> closes, int period);     // Wilder smoothing; null for the first period
class Valuation { int? peX100; int? pbX100; }
Valuation valuationAt(MarketSnapshot s, Company company, int priceKurus, int nowMs);
```
Dönem ekrandaki mumların sayısıdır: 1H ve 1A'da saat, Tümü'nde gün. 1G'de göstergeler kapalıdır.

- [ ] Başarısız testler:
  - `sma([10, 20, 31], 2)` → `[null, 15, 26]`; `sma([10], 2)` → `[null]`.
  - `rsi([44, 45, 43, 46, 45], 3)` → ilk üçü `null`, sonra 66,67 ve 53,33 (±0,01). Hep artan → 100; hep azalan → 0; hiç değişmeyen → 50.
  - F/K: fiyat 4.000, 1.000.000 hisse, dört bilanço 6.000.000 → `1282`. PD/DD: defter 2.400 → `167`.
  - 3 bilanço → `peX100` `null`; dört bilançonun toplamı ≤ 0 → `null`; 5 bilançodan son 4'ü; gelecekteki bilanço sayılmaz; defter 0 → `pbX100` `null`.
  - Çok büyük değerler `BigInt` ile doğru; int64'e sığmayan sonuç `null`.
- [ ] Uygula. Commit: `feat(app): moving average, RSI and valuation ratios`.

### Task 6: İlerleme deposu, denetleyici ve kilitler (#39, #40, #41)

**Files:** Create `data/ledger/progress_store.dart`; Modify `ledger_rows.dart`, `ledger_store.dart`, `account_controller.dart`, `domain/account.dart` (`TradeError.levelLocked`), `ui/trade/trade_texts.dart` + ARB `errorLevelLocked`, test yardımcıları; Test `test/data/ledger/{progress,level_lock}_test.dart`, `test/ui/account_controller_test.dart`. **Bağımlı:** 1, 3, 4.

**Interfaces — Produces:**
```dart
class ProgressState { int level; Map<String, int> lessonsDone; Set<String> popupsSeen;
  LevelCheck? next; LevelRule? nextRule;               // null at the last level
  int createdMs; int? newsSeenMs; Map<String, int> companyNewsSeenMs; int levelShown; }
class ProgressStore {
  ProgressStore(LedgerDatabase db);
  Future<ProgressState> load(MarketSnapshot s);
  Future<ProgressState> evaluate(MarketSnapshot s);    // may raise the level; one transaction
  Future<void> completeLesson(String id);              // idempotent, time = cursor
  Future<void> markPopupSeen(String id);
  Future<void> markNewsSeen(int seenMs, {String? companyId});   // never moves back
  Future<void> markLevelShown(int level);
}
// AccountController: ProgressState? get progress; and the four write methods, Future<bool>, never throw
```

- Değerlendirme yakalamadan sonra, yeni bir piyasa günü kapandıysa ya da ders tamamlandıysa çalışır; her tick'te çalışmaz. Aynı kuyruktadır.
- Ders ve pop-up yazımı için defterin açık olması yeter; `clockBehind` ve `dataEnded` bunu engellemez. Defter hiç açılmadıysa (ilk açılış, internet yok) ders okunur, tamamlama `false` döner ve ekran nedenini yazar.
- `placeStop` ve sektör fonu **alımı** seviye yetmezse `levelLocked` döner; denetim ortak başlangıç adımlarından (a-e) sonra, akışın ilk denetimidir. İptal, satış, bekleyen emrin gerçekleşmesi ve zarar kesin tetiklenmesi seviyeye bakmaz. Evrende bulunmayan fon kilitli sayılmaz.
- Faz 5 testleri 1. seviyede emir koyar: `ledger_harness.dart`'a `raiseLevel(db, level)` eklenir ve o testler 3. seviyede başlar.

- [ ] Başarısız testler:
  - 3 iyi gün + 1. seviyenin 5 dersi → seviye 2, tek `level_events` satırı; ikinci `evaluate` hiçbir şey yazmaz. 4 dersle seviye 1 kalır.
  - 40 gün kapalı kalıp açılan defter: `attained_ms` şartın sağlandığı kapanıştır, açılış anı değildir.
  - 2. seviyeden önceki iyi günler 3. seviyeye sayılmaz.
  - Seviye 2'den sonra portföy −%30 → seviye 2 kalır.
  - Cihaz saati 30 gün ileri, veri 12 saat ileri → en çok bir yeni gün sayılır; saat düzelince seviye ve defter tutarlıdır (`runAudit` boş).
  - Olay yazılıp `progress` yazılmadan hata → ikisi de yok.
  - 1. seviyede `placeStop` → `levelLocked`, satır yok. v1'den gelen etkin emir 1. seviyede tetiklenir ve iptal edilebilir. `TKFN` alımı `levelLocked`, satışı çalışır; `KMBR` ve `DNGE` alımı çalışır.
  - Aynı ders iki kez → tek satır, ilk zaman kalır. `markNewsSeen(400)` sonra `(300)` → 400.
  - Seviye değişimi dinleyicilere tek bildirim gönderir.
- [ ] Uygula; her test sonunda `runAudit` boş. Commit: `feat(app): store progress, raise levels and lock tools by level`.

### Task 7: Ekran tasarımı ve ofis görselleri (Figma, onay kapısı) (#41)

360×800 dp, mevcut Figma dosyasında "Faz 6 ekranları": 21 Haber sekmesi, 22 hissenin haberleri, 23 ders listesi, 24 ders sayfası ve mini görev, 25 pop-up, 26 seviye penceresi (şartlar ve ilerleme), 27 seviye atlama, 28 küçük ofis, 29 büyük ofis, 30 kilitli araçlar, 31 mum grafiği, 32 göstergeler, 33 değer tablosu.

- Görseller: `small_office.png`, `big_office.png`; 360×736 dp sahne, 1x/2x/3x. Monitör ekranı aynı yerde kalır (`kMonitorHitArea` 58,336 – 244×150). Kişi, marka, logo ve okunur yazı yok.
- Boyut: görsel başına üç yoğunluk toplamı ≤ 150 KB, iki görsel ≤ 300 KB (bugünkü `home_desk` 140 KB).
- Kaynak: mevcut görsel gibi Figma AI, sonra elle düzeltme (Karar 7). Kullanım şartları görev sırasında okunur; kaynak, tarih ve lisans notu `docs/tasarim-ekranlar.md`'ye yazılır.

- [ ] Çizilir, belgeye tablo olarak yazılır. **Kullanıcı onayı olmadan Görev 11'e geçilmez.**

### Task 8, 9, 10: Ders metinleri, 1., 2. ve 3. seviye (#39)

**Files:** Create `app/assets/lessons/tr/`: Görev 8 → 1-5. dersler, Görev 9 → 6-13, Görev 10 → 14-17. **Bağımlı:** Görev 4. Birbirine paralel yürür.

- [ ] Katalog tablosundaki örnek, görev ve notla yazılır. Dil: kısa cümle, "sen", 13 yaşında bir okurun bileceği kelimeler; her terim ilk geçişte açıklanır.
- [ ] `haber` ve `tuzak-soylenti` yeni modele uyar: etkinin çoğu anında gelir; söylentilerin 10'da 7'si doğrulanır ama fiyat bunu içerdiği için "10'da 7 kazandırır" yazılmaz. "Haber çıkınca hemen al" anlamına gelen cümle yoktur; haberden önceki küçük hareketin kesin işaret olmadığı söylenir.
- [ ] `flutter test test/content` yeşil. İnceleme ajanı her dersteki hesabı yeniden yapar, her gerçek hayat cümlesini doğru / belirsiz / yanlış diye işaretler; belirsiz cümle çıkarılır ya da genelleştirilir.
- [ ] **Kullanıcı 17 dersi okur ve onaylar.** Commit'ler: `feat(app): level 1 lessons`, `level 2 lessons`, `level 3 lessons`.

### Task 11: Eğitim ekranı ve pop-up (#39)

**Files:** Create `ui/education/{education_screen,lesson_screen,lesson_popup}.dart`; Delete `education_placeholder.dart`; Modify `main.dart` (rota), `app_shell.dart`, `stock_screen.dart`, `fund_list.dart`, `trade_sheet.dart`, `fund_order_sheet.dart`, ARB; Test `test/ui/{education,lesson_popup}_test.dart`.

**Interfaces — Produces:** `Future<void> maybeShowLesson(BuildContext context, LessonTrigger trigger)`; `LessonScreen(id)`, rota `/lesson`.

- `newsTab` ve `rumorSeen` Görev 12'de, `candleChart`, `indicators` ve `valuationTable` Görev 14'te bağlanır; diğer yedi tetik burada.
- Liste seviyelere bölünür; her bölümde "3/5 ders". Sıradaki ders vurgulanır. Üstte seviye özeti (Görev 13'te pencereye bağlanır).
- Pop-up: başlık, tek cümle, "Dersi aç" / "Şimdi değil". İkisi de görüldü yazar. Ders tamamlanmışsa çıkmaz. Pencere (sheet) açıkken bekler ve kapanınca gösterilir; bir ekran açılışında en çok bir pop-up.

- [ ] Başarısız testler: hisse ekranı ilk açılış → `al-sat` pop-up'ı; "Şimdi değil" ve uygulama yeniden kurulunca yok; işlem penceresi açıkken pop-up yok, kapanınca `komisyon`; iki tetik aynı anda → biri, diğeri sonraki açılışta; yanlış yanıt açıklamayı gösterir ve ders tamamlanmaz; doğru yanıt tamamlar ve sayaç `1/5` olur; `real_life` "Unutma: gerçek hayatta" başlığıyla görünür; internet yok ve defter açılmamışken ders okunur, tamamlama nedenini yazar; bozuk ders dosyası → hata durumu, liste çalışır.
- [ ] Uygula. Commit: `feat(app): lessons, mini tasks and first-encounter pop-ups (Closes #39)`.

### Task 12: Haber ekranları (#38)

**Files:** Create `ui/news/{news_tab,news_row,stock_news_sheet,news_texts}.dart`, `scripts/tests/test_news_arb.py`; Delete `news_placeholder.dart`; Modify `monitor_screen.dart`, `stock_screen.dart`, `widgets/local_time.dart`, ARB; Test `test/ui/news_test.dart`.

**Interfaces — Produces:** `String newsText(AppLocalizations l10n, Universe u, FeedItem item, String locale, ToLocal toLocal)`.

- Satır: etiket, metin, saat; gün başlıkları telefonun saat dilimiyle. Şirket haberine dokunmak hisse ekranını açar. Listenin sonunda "7 günden eski haberler gösterilmez; uzun vadeli haberler 21 gün kalır."
- Sekme görünür olunca listedeki en yeni haberin zamanı `markNewsSeen` ile yazılır; ekran açıkken gelen haber de görülmüş sayılır.

- [ ] Başarısız testler:
  - `test_news_arb.py`: `news_templates_v2.json`'daki 32 şablonun her birinin ARB anahtarı vardır ve `tr` metni `text_tr` ile aynıdır; `en`'de de anahtar vardır. Yeni şablon eklenip ARB unutulursa CI kırılır.
  - `contract_win`, BLKS → `Bulutkuşu Yazılım büyük bir sipariş aldı.`; `sector_slump`, `food` → `Gıda sektöründe satışlar yavaşladı.`
  - `rumor_denied_company`, SFBT → etiket `Yalanlandı`, altında ilk söylentinin metni; söylentinin satırında `Sonradan yalanlandı`. Yalanlamadan 10 sn önce ikisi de yoktur ve ekranda sonucun beklendiğine dair söz geçmez.
  - Bilinmeyen `template_id` → `Bulutkuşu Yazılım hakkında yeni bir haber var.`; bilinmeyen şirket `XXXX` → `XXXX hakkında yeni bir haber var.`; istisna yok.
  - Saat 10 sn ilerleyince o ana kadar gizli olan haber listeye girer; hisse ekranında nokta yanar, liste açılınca söner ve yeniden başlatmada sönük kalır. Gelecek haber noktayı yakmaz.
  - Haber yoksa boş durum metni; veri bayatsa mevcut bant.
- [ ] Uygula. Commit: `feat(app): news tab and per-stock news (Closes #38)`.

### Task 13: Seviye, ofis ve kilit ekranları (#40, #41)

**Files:** Create `ui/level/{level_sheet,level_up_dialog,lock_note}.dart`; Modify `office_screen.dart`, `profile_screen.dart`, `stop_sheet.dart`, `holding_card.dart`, `fund_list.dart`, `fund_screen.dart`, ARB; Test `test/ui/{level,office,lock}_test.dart`.

**Interfaces — Produces:** `Future<void> showLevelSheet(BuildContext)`; `LockNote(Feature feature)`; `String officeAsset(int level)` (3'ün üstü büyük ofis).

- Zarar kes penceresine tek cümle eklenir: "Büyük bir haberde fiyat birden düşerse satış daha düşük fiyattan olabilir."
- Seviye çipi dokunulabilir olur ve kuraldaki her şart için bir satır gösteren seviye penceresini açar: hedef tutar, "2/3 gün", en büyük hisse payı, "4/5 ders". Ofisteki başka hiçbir nesne dokunulabilir olmaz (#76).
- Seviye atlama penceresi yeni unvanı, ofisi ve açılan araçları gösterir; `level_shown` yazılana kadar her açılışta yeniden gelir. İşlem penceresinin üstüne çıkmaz.

- [ ] Başarısız testler: seviye 1, 2, 3 → `home_desk`, `small_office`, `big_office` ve çip `Seviye 2 · Yatırımcı · Küçük ofis`; hedef tutar `₺102.000,00`; 1. seviyede hisse satırında `2. seviyede açılır`, dokununca seviye penceresi; 1. seviyede etkin emri olan satır emri gösterir ve iptal eder; `TKFN` ekranında AL kapalı ve nedeni yazılı, SAT açık; uygulama atlama penceresi görülmeden kapanırsa sonraki açılışta çıkar, görüldükten sonra çıkmaz; işlem penceresi açıkken kazanılan seviye, pencere kapanınca gösterilir.
- [ ] Uygula; monitör geçişi (NFR-01) bozulmaz. Commit: `feat(app): levels, office upgrades and locked tools (Closes #40, Closes #41)`.

### Task 14: Mum grafiği, göstergeler, değer tablosu (#42)

**Files:** Create `ui/stock/{candle_painter,indicator_panel}.dart`, `ui/monitor/valuation_list.dart`; Modify `stock_screen.dart`, `price_chart.dart`, `market_tab.dart`, `monitor_screen.dart`, ARB; Test `test/ui/{candle_chart,indicator,valuation}_test.dart`.

- Çizgi / Mum seçimi ve "Göstergeler" düğmesi grafiğin parçasıdır; hisse ekranına başka bilgi eklenmez (`tasarim.md`). Dar ekranda komşu mumlar birleştirilir (ilk açılış, en yüksek, en düşük, son kapanış).
- Değer tablosu Piyasa sekmesindeki üçüncü bölümdür (Hisse | Fon | Değer): ad, fiyat, F/K, PD/DD; başlığa dokununca sıralanır, "—" hep sondadır. Renk ve "ucuz/pahalı" sözü yoktur.
- #73: seri yalnız yeni tick'te, dönem ya da veri değişince kurulur; kesikli çizgi `computeMetrics` yerine `drawLine` ile çizilir.

- [ ] Başarısız testler: 2. seviyede mum açılır, 1. seviyede kilitlidir; 300 mum 150 sütuna birleşince ilk sütunun en yükseği iki mumun en yükseğidir; 1G'de göstergeler kapalı ve nedeni yazılı; RSI ekranda `66,7` ve okuyucuda `RSI 100 üzerinden 66,7`; F/K `12,82`, PD/DD `1,67`; bilanço eksikse `—`; aynı tick'te yeniden çizim seriyi yeniden kurmaz (kurucu sayacı 1).
- [ ] Uygula. Commit: `feat(app): candle chart, indicators and valuation table (Closes #42)`.

### Task 15: Veri yenilemesini hafiflet (#72)

**Files:** Modify `data/market_repository.dart`, `market_controller.dart`; Test `test/data/market_repository_test.dart`, `test/ui/market_controller_test.dart`.

- Doğrulama ve ayrıştırma `Isolate.run` içinde çalışır. Manifest ve imza, bu süreçte zaten doğrulanıp yüklenmiş kopyayla bayt bayt aynıysa dosyalar yeniden okunmaz.
- Öne gelişte manifest **her zaman** istenir; süreye bağlı atlama yapılmaz, çünkü saat düzeltmesi ondan gelir ve işlem onu bekler (Faz 5). 30 dakikalık zamanlayıcı arka planda durur.

- [ ] Başarısız testler: değişmeyen ikinci yenileme yalnız 2 istek yapar ve hiçbir veri dosyasını okumaz; saat yine güncellenir; diskteki dosya bozulmuşsa yeni süreçte bulunur; arka planda 2 saat geçince zamanlayıcı istek yapmaz; bozuk veri isolate'ta da önceki veriyi korur.
- [ ] Uygula. Commit: `perf(app): verify and parse market data off the UI isolate (Closes #72)`.

### Task 16: Erişilebilirlik, ölçüm, cihaz denemesi

- [ ] Yeni ekranlar `accessibility_test.dart`'a eklenir (360×640 dp, %200 yazı, dokunma alanı, etiket, kontrast); TalkBack listesi güncellenir. Kilit yalnız simgeyle anlatılmaz.
- [ ] A36 5G'de: NFR-01 ≤ 500 ms, NFR-02 ortanca ≤ 3.000 ms, öne gelişte kare atlaması; APK farkı (hedef ≤ 0,5 MB).
- [ ] Elle: Faz 5 sürümünün üstüne kurulum (etkin zarar kes ve fon emriyle), haberin tam anında görünmesi, uçak modunda ders bitirme, cihaz saatini 1 gün ileri alma, seviye atlama (deneme sürümünde düşük eşikle).
- [ ] Mutasyon denemesi: gün sayacı, yoğunlaşma sınırı, haberin "şimdi" süzgeci, kilit denetimi.

### Task 18: Uzun yoklukta zarar kes fiyatı

**Files:** Modify `app/lib/domain/market_events.dart` (`_candleHit`), `docs/veri-modeli.md` §7 "Mum yedeği"; Test `app/test/domain/market_events_test.dart`. 16'dan önce biter; öbür görevlere bağlı değildir.

**Neden:** tick'ler 2 gün durur; daha eski bir satış mumdan hesaplanır. Haber sıçramasında mumun açılışı tetiğin üstünde, bütün düşüş mumun içindedir. Bugünkü kural o zaman tam tetik fiyatını verir. Ölçüm (60 tohum, %5 aşağıda 3.749 satış, tetiğe göre ortalama):

| Kural | Saatlik mum | Günlük mum |
| --- | --- | --- |
| Çevrimiçi (tick) | −%0,72 | −%0,72 |
| Bugünkü `min(açılış, tetik)` | −%0,17 | %0,0 |
| **Önerilen `min(açılış, tetik, kapanış)`** | −%1,15 | −%1,77 |
| `en düşük` | −%1,64 | −%2,87 |

Önerilen kural çevrimiçinden biraz kötüdür; böylece kapalı durmak kazandırmaz. Tam eşitlik mumdaki bilgiyle kurulamaz. İkinci seçenek farkı bilinen sınır olarak kabul etmektir; önerilmez, çünkü değişiklik tek satırdır.

- [ ] Başarısız testler (tam mum, tetik 9.000 kuruş; açılış/en yüksek/en düşük/kapanış → satış):
  - 9.500/9.600/8.000/8.200 → 8.200; 9.500/9.600/8.900/9.300 → 9.000; 8.800/9.200/8.700/9.100 → 8.800; 8.800/8.900/8.400/8.500 → 8.500; 9.500/9.600/9.001/9.100 → satış yok.
  - Aynı dört sonuç günlük mumda; satış anı kovanın son tick'i olarak kalır.
  - Yarım mum (imleç ya da emir içinde) değişmez: yalnız kapanış ≤ tetik ise kapanıştan.
  - Aralığı tek seferde ve iki adımda işlemek aynı satışı verir; tick varken sonuç değişmez.
- [ ] Uygula; `trades_match_stop_order` şartı (`fiyat ≤ tetik`) korunur. Önceden kaydedilmiş satışlar değişmez.
- [ ] Belge: "Fiyat: `min(open, tetik, close)`". Commit: `fix(app): do not give a better stop price after a long absence`.

### Task 17: Faz kapanışı

- [ ] `CHANGELOG.md` (`app-v0.4.0`), `pubspec` sürümü (Faz 5'in kapanış sürümünden sonraki), `docs/plan.md`, `docs/gereksinimler.md` (izlenebilirlik FR-09…12; açık soru 8 ve 10 kapanır), `docs/{guvenlik,mimari,veri-modeli}.md`, `README.md`, `CLAUDE.md`. #20 kapanır; #21'e lig sorusu, Faz 7'ye eşitleme kuralı yazılır.
- [ ] Tam doğrulama: motor testleri + kapsama, ruff, `sync_config --check`, l10n ve drift üretim denetimi, `flutter analyze`, `flutter test --coverage` + `check_dart_coverage.py`, sürüm APK'sı. Kod incelemesi, PR, backlog gözden geçirme.

---

## Gereksinim ve MASVS-L1 kontrol listesi

- [ ] **FR-09** haber metni şablondan, etki gücü yok (2, 12) · **FR-10** söylenti tanımı ve dersi (0, 9) · **FR-11** ders, not, pop-up (4, 8-11) · **FR-12** seviye, ofis, kilit (3, 6, 13, 14) · **NFR-10** ARB ve dil başına ders (4, 12).
- [ ] Göç yedeği uygulamanın özel klasöründe; başarılı açılış ve temiz denetimden sonra silinir. (1)
- [ ] Yeni izin, ağ isteği, paket ya da dışa açık bileşen yok. (hepsi)
- [ ] İlerleme kaydında kişisel veri yok; günlüklerde seviye, ders ya da bakiye yok. (6, 16)
- [ ] Haberdeki kimlikler yalnız düz metin olarak gösterilir; dosya yolu, rota ya da SQL'e metin olarak eklenmez. Hisse ekranı yalnız evrende bulunan şirket için açılır. (12)
- [ ] Yerel hile (dosyayı kök erişimiyle değiştirme) kabul edilmiş risk olarak kalır.

## Belgelerde bulunan çelişkiler

1. `tasarim.md` 1. seviyede "hisse fonu" açar; evrende böyle bir fon yok (para piyasası, karma ve 5 sektör fonu var). → Karar 6
2. `tasarim.md` ilkelerde "ilerleme öğrenmeyle açılır" der, atlama şartında dersi saymaz. → Karar 2
3. `tasarim.md` "sinyaller 10'da 7 tutar" der; eski motorda söylenti fiyatta 10'da 5-6 tutuyordu. → Faz 6a ile söylentilerin 10'da 7'si doğrulanır.
4. #75 mum grafiğini "Faz 6'da planlı" sayar; `tasarim.md` ve `plan.md`'de yalnız dersi var. → Karar 5
5. `tasarim.md` > Açık kararlar'da "iki grafik yan yana" maddesi işaretli, yanıtı yazılı değil. → Karar 8
6. FR-12 temettüyü kilitli araç sayar; Faz 5 herkese öder. → Karar 3
7. `plan.md` 2.5 haber metinlerinin Faz 4'te ARB'ye aktarıldığını yazar; aktarılmamış. 2.6 bilançoyu haber sayar; `news.json`'da yok. → Görev 2 ve 12 çözer.

## Kararlar (kullanıcı, 2026-12-23)

1. **Seviyeler (#20):** 2. seviye +%2 ve 3 piyasa günü, 3. seviye +%10 ve 7 gün; tek hisse en çok %50; unvanlar Stajyer, Yatırımcı, Uzman; kapalı geçen günler sayılır. Şartlar oynanışa göre değişebilir, bu yüzden `config/levels.json`'dadır.
2. **Dersler seviye şartıdır:** bulunduğu seviyenin bütün dersleri.
3. **Temettü:** her seviyede ödenir; 2. seviyede dersi açılır.
4. **Haberin gücü:** eski model kabul edilmedi. Etki haber anında gelir, yalan haber kısa sürede silinir, uzun vadeli haber ayrıdır. → [Faz 6a](2026-12-23-faz-6a-haber-modeli.md); kalan etkinin belirsizliği onaylandı, oradaki 3 küçük karar açıktır.
5. **Mum grafiği** 2. seviyede açılır.
6. **1. seviyenin ikinci fonu** Denge Karma Fon'dur. Kullanıcının istediği "tek sektöre ait fon" zaten vardır: 5 sektör fonu, 2. seviyede.
7. **Ofis görselleri** şimdi çizilir, sonra düzeltilir.
8. **Yan yana iki grafik** yok.
9. **Mini görev** 3 seçenekli küçük sorudur.

## Açık kararlar

Bu planda yeni karar yoktur. Faz 6a'nın üç kararı (büyük haberlerin sıklığı, yalanlamanın zamanı, haber listesinin süresi) bu planın Görev 2, 9 ve 12'sini etkiler. Ayrı onay kapıları sürer: Görev 7 (Figma), Görev 8-10 (ders metinleri).
