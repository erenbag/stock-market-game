# Faz 2b: Süreç, kalite ve güvenlik temeli — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Faz 3'ten önce projeyi yazılım geliştirme yaşam döngüsünün (SDLC) her adımı için yazılı bir süreçle, iş takibiyle, veri modeliyle, test stratejisiyle ve güvenlik kurallarıyla donatmak.

**Architecture:** Ürün kodu yazılmaz. Çıktılar üç türlü:
- `docs/` altında kısa ve kalıcı dokümanlar: süreç, gereksinimler, mimari ve kararlar (ADR), veri modeli, test stratejisi, güvenlik.
- GitHub ayarları: backlog, pano, dal koruması, Dependabot.
- CI'ya eklenen iki denetim: kapsama eşiği ve sabitlenmiş action sürümleri.

Her doküman bir sayfayı geçmemeye çalışır. Amaç şişirmek değil, karar ve kuralı tek yerde tutmak.

**Tech Stack:** GitHub Issues/Projects/Milestones, Dependabot, branch protection, pytest-cov, hypothesis; Faz 5 için drift (SQLite), Faz 7 için Supabase (Postgres + Auth + RLS).

**Spec:** `docs/tasarim.md` (onaylı), `docs/plan.md`

## Global Constraints

- Konuşma ve dokümanlar Türkçe; kod, yorum, commit, issue başlıkları İngilizce (issue gövdesi Türkçe olabilir).
- Ürün kodu yazılmaz; yalnızca doküman, CI denetimi ve GitHub ayarı.
- GitHub'da ayar değiştiren her adım (issue açma, dal koruması, Dependabot, pano) uygulanmadan hemen önce kullanıcıya ayrıca sorulur.
- Gizli bilgi commit edilmez; dokümanlarda örnek değerler açıkça sahte olur.
- Yeni bağımlılık yalnızca geliştirme bağımlılığı olarak eklenir (pytest-cov, hypothesis). Ürüne giren bağımlılık eklenmez.
- Mevcut testler ve CI yeşil kalır.

## Review Focus

1. **Doküman şişmesi:** her doküman tek bir soruya cevap verir; aynı bilgi iki yerde yazılmaz, diğer yere bağlantı verilir. Doğrulama: son görevde çapraz kontrol.
2. **Kural var, uygulayan yok:** her kural ya bir CI denetimine, ya PR şablonundaki bir maddeye, ya da `CLAUDE.md`'deki bir çalışma adımına bağlanır. Sahipsiz kural yazılmaz.
3. **Dal koruması tek geliştiriciyi kilitler:** kullanıcı kendi PR'ını birleştirebilmeli. Onay sayısı 0, ama yeşil CI ve PR zorunlu. Doğrulama: korumadan sonra deneme PR'ı.
4. **Kapsama eşiği mevcut CI'ı kırar:** eşik önce ölçülür, ölçülen değerin altına konur. Doğrulama: CI yeşil.
5. **Veri modeli kâğıtta kalır:** Faz 5 planı bu dokümana dayanmak zorunda. Tablolar, kısıtlar ve işlem sınırları test edilebilir cümlelerle yazılır.

---

## SDLC eksik analizi (bu planın gerekçesi)

| SDLC adımı | Şu an olan | Eksik | Görev |
| --- | --- | --- | --- |
| Planlama | Faz planları, onay kuralı, Kararlar tablosu | Backlog, iş takibi, öncelik, kapsam kuralı | T1, T2 |
| Gereksinim analizi | `tasarim.md` (onaylı vizyon) | Numaralı işlevsel/işlevsel olmayan gereksinimler, kabul ölçütleri, izlenebilirlik | T3 |
| Tasarım | Motor mimarisi plan içinde, Kararlar tablosu | Mimari özeti, ADR kayıtları, veri modeli (SQLite + Supabase), tehdit modeli | T4, T5, T7 |
| Geliştirme | TDD, kod incelemesi, Conventional Commits | Yazılı "Hazır" ve "Bitti" tanımı; test-önce kuralının kanıt şartı | T1, T6 |
| Test | 141 motor testi, CI, altın test | Yazılı test stratejisi, kapsama ölçümü, özellik tabanlı test, uygulama testi yok | T6 |
| Dağıtım | Faz 3 planlı | Sürümleme (SemVer), CHANGELOG, yayın kontrol listesi, ortamlar (dev/prod) | T1, T8 |
| Bakım ve işletme | — | İzleme, olay günlüğü, geri alma, yedek, bağımlılık güncelleme | T7, T8 |
| Güvenlik (her adımda) | Secrets, gizli bilgi taraması, şifreli durum, CI en az yetki | Dal koruması, Dependabot, sabitlenmiş Actions, `SECURITY.md`, tehdit modeli, faz bazında güvenlik kontrolleri | T7 |

---

### Task 1: Süreç dokümanı (yöntem, Hazır/Bitti tanımı, sürümleme)

**Files:**
- Create: `docs/surec.md`
- Modify: `CLAUDE.md` (Çalışma şekli bölümü: `docs/surec.md`'ye bağlantı, kapsam kuralı, test-önce kuralı)

**İçerik (karar):**
- **Yöntem:** Kanban (tek geliştirici için; sprint yok, akış var, aynı anda en çok 2 iş "yapılıyor"da).
  - Her iş test-önce (TDD) yapılır: önce başarısız test, sonra kod.
  - Kabul ölçütleri Verilen / Olduğunda / O zaman biçiminde yazılır (BDD tarzı).
  - Kısa ömürlü dallar ve PR kullanılır, her PR'da CI çalışır.
  - Fazlar milestone olur.
- **Hazır tanımı (bir iş başlamadan önce):** kabul ölçütü var, bağımlı karar verilmiş, test yaklaşımı yazılı, tahmini boyut S/M/L.
- **Bitti tanımı (bir iş kapanmadan önce):**
  - Testler önce yazıldı (RED kanıtı raporda).
  - CI yeşil, kod incelemesi yapıldı.
  - Doküman ve CHANGELOG güncel, güvenlik maddeleri işaretli.
  - Issue PR'la kapandı (`Closes #N`).
- **Kapsam kuralı:** yeni fikir koda girmez, `idea` etiketiyle backlog'a girer. Bir faza alınmasına kullanıcı karar verir. Her faz sonunda backlog birlikte gözden geçirilir: gereksizler kapatılır, borçlar sıraya alınır.
- **Sürümleme:**
  - Uygulama ve motor SemVer kullanır (`0.x` ilk yayına kadar). Şema sürümü ayrıdır (`schema_version`).
  - `CHANGELOG.md` "Keep a Changelog" biçiminde tutulur.
  - Etiketler: `engine-vX.Y.Z`, `app-vX.Y.Z`.
- **Ortamlar:** `dev` (yerel, `--dev --no-encrypt`), `prod` (Actions + Pages). Faz 7'de Supabase için ayrı `dev` projesi ya da yerel Supabase CLI.

- [ ] **Step 1:** `docs/surec.md` yaz (en çok ~1 sayfa).
- [ ] **Step 2:** `CHANGELOG.md` oluştur. `Unreleased` bölümüne Faz 1 ve 2'yi özetle; `engine-v0.2.0` olarak işaretle.
- [ ] **Step 3:** `CLAUDE.md` Çalışma şekli bölümüne 4 madde ekle: yöntem bağlantısı, kapsam kuralı, test-önce kanıtı, Bitti tanımı bağlantısı.
- [ ] **Step 4:** Commit `docs: add development process, definition of done and changelog`

### Task 2: Backlog ve iş takibi (GitHub) — kullanıcı onayıyla

**Files:**
- Create: `.github/ISSUE_TEMPLATE/feature.yml`, `bug.yml`, `tech_debt.yml`, `decision.yml`, `config.yml`; `.github/pull_request_template.md` (Bitti tanımı onay kutuları + güvenlik maddeleri)

**GitHub tarafı (uygulamadan önce kullanıcıya sorulur):**
- Etiketler: `type:feature`, `type:bug`, `type:debt`, `type:idea`, `type:decision`, `area:engine`, `area:app`, `area:pipeline`, `area:docs`, `area:security`, `prio:high|medium|low`, `size:S|M|L`.
- Milestone'lar: `Faz 3: Yayın hattı`, `Faz 4: Flutter iskeleti`, `Faz 5: İşlem`, `Faz 6: Haber ve eğitim`, `Faz 7: Hesap ve yayın`, `2. aşama`.
- Proje panosu (GitHub Projects): Backlog → Hazır → Yapılıyor (en çok 2) → İnceleme → Bitti.
- Açılacak issue'lar:
  - Faz 2'nin ertelenen küçükleri (PR #2 "Deferred items"), her biri `type:debt`.
  - Faz 3'e taşınan Faz 1 küçükleri (`CLAUDE.md` Durum).
  - Açık kararlar (`tasarim.md`): oyun adı, seviye rakamları, lig kuralları.
  - Faz 3-7'nin ana işleri, milestone'larıyla.

- [ ] **Step 1:** Şablon dosyalarını yaz. Bir PR şablonu ekle; onay kutuları Task 1'deki Bitti tanımıyla birebir aynı olsun.
- [ ] **Step 2:** Kullanıcıya açılacak etiket, milestone ve issue listesini göster, onay al.
- [ ] **Step 3:** `gh label create`, `gh api` (milestone), `gh issue create` ile oluştur; pano `gh project create`.
- [ ] **Step 4:** `CLAUDE.md` Durum bölümündeki "Faz 3'te ele alınacak küçükler" satırını issue bağlantısıyla değiştir.
- [ ] **Step 5:** Commit `chore: add issue and pull request templates`

### Task 3: Gereksinimler ve izlenebilirlik

**Files:**
- Create: `docs/gereksinimler.md`

**İçerik:**
- **İşlevsel gereksinimler** (`FR-01…`), `tasarim.md`'nin "İlk sürüm" satırlarından. Her biri tek cümle, kaynak bölümü, fazı ve en az bir kabul ölçütü (Verilen/Olduğunda/O zaman). Örnek:
  - **FR-05 zarar kes.** Verilen: 10 adet hisse ve 40,00 TL tetiği olan bir emir. Olduğunda: tick fiyatı 39,50 TL'ye düşer. O zaman: 10 adet 39,50 TL'den satılır ve komisyon kesilir.
- **İşlevsel olmayan gereksinimler** (`NFR-01…`):
  - Monitöre geçiş ≤ 0,5 sn; uygulama açılışı ≤ 3 sn (orta segment Android).
  - İnternetsiz çalışma; ilk indirme boyutu ≤ 2 MB.
  - Yayın hattının gecikme toleransı ≥ 6 sa; motorun deterministikliği.
  - Kişisel veri en az; 13+ uyumu.
  - Erişilebilirlik: yazı ölçeği %200'de taşma yok, renge tek başına anlam yüklenmez (▲▼ simgesi de var).
  - Çeviri hazırlığı; desteklenen en eski Android sürümü.
- **İzlenebilirlik tablosu:** gereksinim → faz/issue → testin adı. Faz 2 için dolu, sonrası boş.

- [ ] **Step 1:** Gereksinimleri `tasarim.md`'den çıkar. Belirsiz olanları "açık soru" olarak işaretle (uydurma yok).
- [ ] **Step 2:** Faz 2 satırlarını mevcut testlere bağla (ör. `NFR-determinizm → test_golden.py`).
- [ ] **Step 3:** Commit `docs: add numbered requirements with acceptance criteria`

### Task 4: Mimari özeti ve karar kayıtları (ADR)

**Files:**
- Create: `docs/mimari.md`, `docs/adr/0000-template.md`, `docs/adr/0001` … `docs/adr/0009`
- Modify: `docs/plan.md` (Kararlar tablosu ADR'lere bağlantı verir; tablo kalır, ayrıntı ADR'de)

**İçerik:**
- `mimari.md`: bağlam ve kap diyagramları (Mermaid). Parçalar ve aralarındaki akış:
  - Motor → Actions → Pages → Uygulama.
  - Uygulama içinde yerel SQLite.
  - Faz 7'de Supabase.

  Ayrıca güven sınırları ve hangi verinin nerede durduğu (tek tablo).
- ADR'ler (bağlam / karar / sonuçlar / alternatifler):
  1. 0001: statik dosya + zamanlanmış motor (sunucusuz ilk sürüm)
  2. 0002: GitHub Pages
  3. 0003: şifreli durum dosyası repoda
  4. 0004: sayaç tabanlı RNG ve deterministik motor
  5. 0005: para tam sayı kuruş, fon payı tam sayı mikro-pay
  6. 0006: gelecek veri dosyada, uygulama saate göre kırpar
  7. 0007: cihazda SQLite (drift), çevrimdışı öncelikli
  8. 0008: **Supabase (Firebase yerine)**. Kararın gerekçesi ve bilinen sınırları:
     - Avantajları: SQL/Postgres, gerçek işlemler, RLS, açık kaynak, lig ve sıralama sorgularına uygunluk.
     - Ücretsiz planda 1 hafta hareketsiz kalan proje duraklatılıyor. Önlem: yayın hattı düzenli hafif sorgu atar ya da yayından sonra Pro'ya geçilir.
     - Firestore gibi hazır çevrimdışı eşitleme yok; çevrimdışı çalışmayı zaten yerel SQLite sağlar.
     - RLS kuralları yanlış yazılırsa veri sızar; testle güvenceye alınır.
     - Ücretsiz planda en çok 2 aktif proje var.
  9. 0009: Kanban + TDD + kısa ömürlü dallar
- `tasarim.md` "Giriş: Firebase (öneri)" yazıyor. Doküman onaylı olduğu için **değiştirilmez**; ADR-0008 bunun yerini aldığını kaydeder, `plan.md` Faz 7 Supabase'e çevrilir.

- [ ] **Step 1:** ADR şablonu ve 9 ADR'yi yaz (her biri ≤ 25 satır).
- [ ] **Step 2:** `mimari.md` yaz.
- [ ] **Step 3:** `plan.md` Tech Stack ve Faz 7'yi Supabase'e çevir; Kararlar tablosuna ADR bağlantıları ekle; `CLAUDE.md`'deki "Firebase dosyaları" ifadesini "Supabase anahtarları (service role)" olarak güncelle.
- [ ] **Step 4:** Commit `docs: add architecture overview and decision records`

### Task 5: Veri modeli (cihaz SQLite + Supabase) — Faz 5'ten önce onaylanır

**Files:**
- Create: `docs/veri-modeli.md`

**Tasarım kararları (dokümanda gerekçeleriyle yazılır):**
- **Cihazda tek gerçek kaynak:** ilk sürümde al-sat telefonda olur. Kayıt yerel SQLite'tır (drift). Supabase Faz 7'de yedek ve eşitleme içindir.
- **Para:** bütün tutarlar `INTEGER` kuruş; fon payları `INTEGER` mikro-pay (10⁻⁶); ondalıklı sayı (`REAL`) yok.
- **Defter (ledger) yaklaşımı:**
  - Her nakit hareketi değiştirilemez bir satırdır: alım, satım, komisyon, temettü, başlangıç parası.
  - Nakit bakiye bu satırların toplamıdır.
  - Pozisyonlar işlemlerden türetilir. Hız için ayrıca saklanır; tutarlılık testle denetlenir.
  - Hiçbir satır silinmez ya da güncellenmez; düzeltme ters kayıtla yapılır.
- **Tablolar (taslak):**
  - `meta` (şema sürümü)
  - `cash_ledger` (id, time_ms, kind, amount_kurus, ref_trade_id, CHECK kind IN …)
  - `trades` (id, time_ms, instrument_id, side, quantity, price, commission_kurus, source: user | stop_loss)
  - `positions` (instrument_id PK, quantity, cost_basis_kurus)
  - `stop_orders` (id, instrument_id, quantity, trigger_price, status, created_ms, triggered_ms)
  - `dividend_payouts` (company_id, ex_ms, UNIQUE: aynı temettü iki kez ödenmez)
  - `progress` (seviye, dersler), `settings`
- **İşlemler (transaction):** her alım/satım tek bir SQLite işlemidir. Aynı işlemin içinde:
  - nakit ve adet kontrol edilir,
  - `trades` ve `cash_ledger` satırları yazılır,
  - `positions` güncellenir,
  - hata olursa hepsi geri alınır.

  Kısıtlar veritabanında da durur: `CHECK (quantity > 0)`, nakit eksiye düşemez (uygulama katmanında ve tetikleyiciyle iki kat).
- **Kuruş kuralı ve yuvarlama:**
  - Fiyatlar her zaman 2 ondalık basamaktır ve tam sayı kuruş olarak saklanır (42,10 TL = `4210`). Ekranda 100'e bölünerek gösterilir.
  - Ara hesaplar tam sayıyla yapılır. Örnek: komisyon = tutar × 1 / 1000; sonuç kuruşun altına düşerse yarım ve üstü yukarı yuvarlanır (42,1 → 42; 42,5 → 43).
  - Yuvarlama yönü ADR-0005'te tek yerde tanımlanır ve sınır testleri yazılır: 1 kuruşluk işlem, 0,5 kuruş komisyon.
- **Çökme güvencesi:**
  - Alımda iki adım vardır: nakit düşer, pozisyon artar. Bu ikisi tek bir SQLite işleminin (transaction) içindedir. Uygulama ya da telefon ikisinin arasında kapanırsa SQLite açılışta yarım kalan işlemi geri alır. Sonuçta ya ikisi de yazılmıştır ya hiçbiri.
  - Elektrik kesintisinde de son onaylanan işlemin kaybolmaması için WAL günlüğü kullanılır ve `synchronous=FULL` ayarlanır.
  - Çift dokunmaya karşı her emrin istemcide üretilen tekil bir kimliği vardır (`client_order_id UNIQUE`). Aynı emir iki kez yazılamaz.
  - **Testler (Faz 5):**
    - İşlemin ortasında hata fırlatılır: veritabanında hiçbir değişiklik kalmamalıdır.
    - Ayrı bir süreç işlem ortasında öldürülüp veritabanı yeniden açılır: değişmezler (nakit = defter toplamı, adet = alımlar − satımlar) bozulmamalıdır.
    - Aynı `client_order_id` ikinci kez gönderilir: tek işlem kalmalıdır.
- **Geriye dönük olaylar:** uygulama kapalıyken tetiklenen zarar kes ve temettüler açılışta zaman sırasıyla, tek işlem içinde uygulanır. `UNIQUE` kısıtları sayesinde iki kez uygulanmaları mümkün değildir (idempotent).
- **Şema göçleri:** `meta.schema_version` ve drift göç adımları kullanılır. Her göç için "eski veritabanı → yeni" testi yazılır; göç asla veri silmez.
- **Supabase (Faz 7, taslak):**
  - Tablolar: `profiles` (id = auth.uid, kişisel veri yok, yalnızca takma ad isteğe bağlı), `progress_snapshots` (user_id, schema_version, payload jsonb, updated_at).
  - RLS: kullanıcı yalnızca kendi satırını okur ve yazar.
  - Eşitleme: son yazan kazanır, sürüm numarası çakışma denetimi yapar.
  - RLS testleri: yerel Supabase CLI ile başka kullanıcının satırının okunamadığı test edilir.
  - Lig gelince işlemlerin sunucuda doğrulanması ayrı ADR ile ele alınır.
- **Mevcut kodla bağ:** motor dosyalarında fiyat kuruş ve NAV `nav_e4` cinsinden. Fon alım hesabı: pay = tutar × 10⁴ × 10⁶ / nav_e4, aşağı yuvarlama. Yuvarlama kuralı ADR-0005'te yazılı.

- [ ] **Step 1:** `docs/veri-modeli.md` yaz: ER diyagramı (Mermaid), tablo tanımları (SQL DDL taslağı), işlem sınırları, değişmezler (invariant) listesi. Değişmezler Faz 5'te özellik tabanlı testlere dönüşür. Örnek: "nakit = ledger toplamı", "pozisyon adedi = alımlar − satımlar".
- [ ] **Step 2:** Kullanıcıya özetini sun. Faz 5'ten önce onay gerekir. Bu fazda yalnızca taslak olarak işaretlenir.
- [ ] **Step 3:** Commit `docs: add data model for on-device ledger and supabase sync`

### Task 6: Test stratejisi ve CI kapsama denetimi

**Files:**
- Create: `docs/test-stratejisi.md`
- Modify: `engine/pyproject.toml` (dev: `pytest-cov`, `hypothesis`), `.github/workflows/ci.yml` (kapsama eşiği), `CLAUDE.md` (Komutlar: kapsama komutu)
- Test: `engine/tests/test_properties.py` (hypothesis ile ilk 3 özellik testi)

**İçerik:**
- **Test piramidi (oranlar):**
  - Çok sayıda saf birim testi (motor modelleri; Dart alan modeli: `Portfolio`, `TradeService`).
  - Özellik tabanlı testler (hypothesis; Dart'ta glados ya da elle üretilmiş tablolar).
  - Daha az entegrasyon testi (CLI uçtan uca, drift gerçek SQLite ile, Supabase yerel CLI ile RLS).
  - Az sayıda widget ve golden testi (Figma ekranları).
  - Elle yapılan cihaz denemesi (kontrol listesiyle).
- **Test-önce kuralı:** her görev raporunda RED komutu ve çıktısı bulunur; yoksa iş "Bitti" sayılmaz. Hata düzeltmede önce hatayı yeniden üreten test yazılır.
- **Kapsama:**
  - Motor satır kapsaması ölçülür. CI eşiği ölçülen değerin birkaç puan altına konur, düşüşe izin verilmez (hedef ≥ %90).
  - Dart alan katmanı için Faz 5'te aynı kural.
  - Kapsama tek başına kalite değildir; kritik kurallar (komisyon, zarar kes, temettü) için mutasyon denemesi her fazın incelemesinde elle yapılır.
- **Deterministiklik testleri:** altın test, bölünmüş çalışma = kesintisiz çalışma, 50 tohum.
- **Hızlı ve yavaş testler:** `slow` işareti. Yerelde `-m "not slow"` hızlı döngü; CI hepsini çalıştırır.

- [ ] **Step 1 (RED):** `test_properties.py` için 3 özellik testi yaz:
  - `aggregate` her girdide `l ≤ o,c ≤ h` verir.
  - `merge_candles` birleşme sırasından bağımsızdır (aynı kova).
  - `state_to_bytes` → `state_from_bytes` her geçerli durumda birebir aynıdır.

  `hypothesis` kurulu değilken çalıştır → FAIL (ImportError). Kurduktan sonra geçmezse bu gerçek bir hatadır: systematic-debugging ile incele.
- [ ] **Step 2:** `pytest --cov=market_engine --cov-report=term-missing` ile kapsamayı ölç ve rapora yaz.
- [ ] **Step 3:** CI `engine` işine `--cov-fail-under=<ölçülen − 2>` ekle.
- [ ] **Step 4:** `docs/test-stratejisi.md` yaz.
- [ ] **Step 5:** Tam test paketi + ruff → yeşil. Commit `test(engine): add property tests and coverage gate`

### Task 7: Güvenlik: kurallar, tehdit modeli, depo sertleştirme — GitHub adımları kullanıcı onayıyla

**Files:**
- Create: `SECURITY.md` (açık bildirme yolu: GitHub özel güvenlik bildirimi), `docs/guvenlik.md`, `.github/dependabot.yml`
- Modify: `.github/workflows/ci.yml` (action'lar commit SHA'sına sabitlenir, sürüm yorumda), `CLAUDE.md` (Güvenlik kuralları bölümü)

**İçerik:**
- **Tehdit modeli** (STRIDE, kısa tablo). Varlıklar: tohum, durum anahtarı, durum dosyası, yayın dosyaları, kullanıcı ilerlemesi (Faz 7), imza anahtarı. Her biri için tehdit ve önlem.
- **Faz bazında güvenlik kontrol listesi:**
  - **Faz 3:** Actions izinleri iş bazında en az; secrets yalnızca gereken adımda; `pull_request` tetikleyicisinde secrets yok; deploy yalnızca `main`'den; durum dosyası yayınlanmaz.
  - **Faz 4:**
    - Yalnızca HTTPS; indirilen dosyalar şema sürümüyle doğrulanır ve bozuk dosyada çökme olmaz.
    - Sertifika denetimi kapatılmaz.
    - OWASP MASVS-L1 maddeleri (depolama, ağ, platform) kontrol listesi.
  - **Faz 5:** yerel veritabanı kişisel veri tutmaz; yedekleme kuralı.
  - **Faz 7:**
    - Supabase'de RLS her tabloda açık ve test edilmiş.
    - Uygulamada yalnızca `anon` anahtarı; `service_role` asla uygulamaya ve repoya girmez.
    - İmza anahtarı (keystore) repoda değil; Play App Signing kullanılır.
    - Gizlilik politikası; KVKK/GDPR için veri silme isteği; 13+.
- **Depo sertleştirme (GitHub):**
  - `main` dal koruması: PR zorunlu, `engine` ve `app` kontrolleri yeşil olmalı, zorla push ve silme kapalı, onay sayısı 0 (tek geliştirici).
  - Dependabot sürüm ve güvenlik güncellemeleri (pip, pub, github-actions; haftalık, gruplu).
  - Dependabot uyarıları açık.
  - Gizli bilgi taraması ve push koruması zaten açık; korunur.
  - CodeQL: Python için açılır. Dart desteklenmediği için uygulama tarafı MASVS listesiyle elle denetlenir.

- [ ] **Step 1:** `SECURITY.md`, `docs/guvenlik.md`, `dependabot.yml` yaz; `CLAUDE.md`'ye Güvenlik kuralları bölümünü ekle (8-10 madde, her biri bir kontrol noktasına bağlı).
- [ ] **Step 2:** `ci.yml`'deki action'ları tam commit SHA'sına sabitle (`gh api repos/<owner>/<action>/commits/<tag>` ile bul). PR'da CI yeşil.
- [ ] **Step 3:** Kullanıcıya dal koruması, Dependabot ve CodeQL ayarlarını göster, onay al.
- [ ] **Step 4:** Ayarları `gh api` ile uygula. Doğrulama: `gh api repos/.../branches/main/protection` çıktısı; bu fazın PR'ı korumalı dala yeşil CI ile birleşebiliyor.
- [ ] **Step 5:** Commit `chore(security): add security policy, threat model, dependabot and pinned actions`

### Task 8: Ana planı SDLC'ye göre tamamla

**Files:**
- Modify: `docs/plan.md`, `README.md` (Dokümanlar bölümü: yeni dokümanlara bağlantı)

**İçerik:** Faz 3-7'nin her birine dört satır eklenir:
- **Gereksinimler:** FR/NFR numaraları.
- **Bitti ölçütü:** mevcut bitiş ölçütü + Bitti tanımı.
- **Güvenlik kontrolleri:** `guvenlik.md`'deki o faza ait madde.
- **Yayın/işletme:** o fazın dağıtım ve izleme çıktısı.

Plandaki eksik işler eklenir:
- **Faz 3:**
  - Yayın hattı izlemesi: bayat `manifest` uyarısı, başarısız çalışmada issue açılması.
  - Durum dosyası yedeği ve geri yükleme denemesi.
  - Olay günlüğü (runbook): "yayın durdu, ne yaparım".
  - Supabase duraklatma önlemi Faz 7'ye not edilir.
- **Faz 4:** erişilebilirlik kontrolü, uygulama sürüm numarası, çökme raporlama kararı (kişisel veri toplamayan bir çözüm ya da yalnızca Play Console Android vitals; ADR ile).
- **Faz 5:** veri modeli dokümanına dayanır; göç testleri, defter değişmez testleri.
- **Faz 7:**
  - Supabase Auth (anonim → Google/e-posta bağlama `linkIdentityWithIdToken`), RLS testleri, hesap ve veri silme akışı.
  - Gizlilik politikası, mağaza girişi, yayın kontrol listesi, geri alma planı (aşamalı dağıtım).
- **Risk kaydı:** olasılık × etki tablosu (ör. Supabase duraklatma, GitHub Actions kotası, Pages limitleri, tek geliştirici zamanı, kapalı test için 12 testçi bulma).

- [ ] **Step 1:** `plan.md`'yi güncelle (Faz 3-7 ve risk kaydı).
- [ ] **Step 2:** README'ye dokümanlar bölümü ekle.
- [ ] **Step 3:** Çapraz kontrol: aynı bilgi iki yerde mi, kırık bağlantı var mı (Review Focus 1).
- [ ] **Step 4:** Commit `docs: extend master plan with SDLC gates, risks and operations`

### Task 9: Faz sonu

- [ ] Kod ve doküman incelemesi (bütün dal), doğrulama (tam test + ruff + sync --check + flutter analyze/test), `CLAUDE.md` Durum güncellemesi, PR. Dal korumasından sonra ilk PR olduğu için birleştirmenin yeşil CI ile çalıştığı burada görülür.

---

## Bu fazın dışında

Faz 3'ün kendisi (yayın hattı), ürün kodu, Supabase projesinin açılması (Faz 7), Figma ekranları (Faz 4'ten önce).
