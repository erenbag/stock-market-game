# Faz 3: Yayın hattı — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fiyat dosyaları sunucusuz ve kendiliğinden yenilensin. GitHub Actions 6 saatte bir motoru çalıştırır, imzalı dosyaları GitHub Pages'e yayınlar ve şifreli durumu `engine-state` dalına yazar. Hattın bozulduğu fark edilir, durum yedekten geri yüklenebilir.

**Architecture:**
- Her `publish` çalışması önce **bir önceki yayını Pages adresinden indirir**. İndirilen dosyaların imzası (`manifest.sig`) ve her dosyanın SHA-256 özeti doğrulanır. Sonra `advance` çalışır. Yeni çıktı önce Pages'e dağıtılır, ardından şifreli durum `engine-state` dalına commit'lenir.
- Bu sıra bilinçli seçildi. Yayın durumun önünde kalabilir; motor aynı pencereleri yeniden üretir, zarar yok. Durum yayının önüne geçerse motor çıkış kodu 3 ile durur.
- Eski pencereler ayrıca silinmez. İndirme yalnız manifest'te listelenenleri alır, `write_outputs` da 2 günden eski pencereleri zaten listelemez.
- İş mantığı Python'dadır (`market_engine` alt komutları). Workflow YAML'ı yalnız komutları sırayla çağırır. YAML kuralları da testle denetlenir.

**Tech Stack:** GitHub Actions, GitHub Pages (`actions/upload-pages-artifact`, `actions/deploy-pages`), Python 3.12, `cryptography` (Ed25519 imza; zaten bağımlılık), standart `urllib`.

**Spec:** `docs/tasarim.md`, `docs/plan.md` > Faz 3, `docs/gereksinimler.md` (FR-19; NFR-04/05/06/14), `docs/guvenlik.md`, ADR-0001/0002/0003, issue'lar #11–#18, #22–#25, #48–#51.

## Global Constraints

- Gizli bilgiler (`MARKET_SEED`, `STATE_KEY`, `SIGNING_KEY`) yalnız GitHub Secrets'ta durur. Repoya, loglara ve Pages'e girmez. Testler sahte, açıkça "test" adlı anahtarlar kullanır.
- Değerleri benim görmemem için gizli bilgileri kullanıcı kendi terminalinde üretir ve GitHub'a koyar. Bir kopyayı da kendi parola yöneticisine kaydeder. `STATE_KEY` ya da `MARKET_SEED` kaybolursa piyasa sürdürülemez.
- Motor tohumlu ve deterministik kalır. Mevcut 145 test ve %96 kapsama eşiği korunur. Her iş başarısız testle başlar ve RED kanıtı rapora girer.
- Workflow kuralları:
  - Her `uses:` tam SHA'ya sabitlenir.
  - `permissions` iş bazında en az olur.
  - Gizli bilgiler yalnız gereken adımın `env`'inde verilir.
  - `pull_request` olayında gizli bilgi kullanılmaz.
  - Yayın ve durum yazan işler yalnız `main`'den çalışır.
  - Aynı anda tek yayın çalışır (`concurrency`, iptal yok).
- Değerler:
  - `publish` cron'u `17 */6 * * *`.
  - Tazelik eşiği 8 saattir; denetim 2 saatte bir çalışır.
  - Durum yolu `engine-state` dalında `state/engine.state.enc`.
  - Pages adresi `https://erenbag.github.io/stock-market-game/`.
- Şema sürümü 1 kalır. Yeni alanlar (`files`, `manifest.sig`) eklemelidir, eski okuyucuyu bozmaz.
- Faz 2b süreci geçerlidir: issue başına iş, `Closes #N`, CHANGELOG ve Bitti tanımı.

## Review Focus

1. **Yarım kalan çalışma.** Durum commit'lendi ama Pages dağıtılmadı ya da tersi oldu; iki ardışık çalışma çakıştı; ağ indirme yarıda kesildi. Beklenen: yayın hiçbir durumda durumun gerisinde kalmaz. Kalırsa motor çıkış kodu 3 ile durur ve issue açılır, sessiz bozulma olmaz. Bunu Görev 3 ve 4'ün testleri sabitler.
2. **Değiştirilmiş ya da eksik indirme.** Pages'teki bir dosya değişmiş, eksik ya da imza yanlış olabilir. Beklenen: `fetch` reddeder (çıkış 3), yanlış veriyle `advance` çalışmaz. Görev 2 ve 3 kapsar.
3. **Gizli bilginin sızması.** Hata mesajında, logda, `--dev` uyarısında ya da yayınlanan dosyada anahtar veya tohum görünmemeli. Görev 2, 4 ve 7'nin testleri sabitler.
4. **Zamanlama durursa fark edilmemesi.** Cron gecikir ya da GitHub 60 günlük kural yüzünden zamanlamayı kapatır. Beklenen: 8 saatten eski manifest denetimde kırmızı olur ve issue açılır. Görev 5 kapsar.
5. **Geri yükleme hiç denenmemiş yedek.** Beklenen: eski bir durumdan yeniden üretilen pencereler, canlı yayındakilerle bayt bayt aynı çıkar. Görev 6 kapsar.

---

## Görevler

### Task 1: Config temizliği ve yayın ayarları (#12, #13, #14)

**Files:** Modify `engine/market_engine/config.py`, `config/game.json`, `scripts/sync_config.py`, `app/lib/config/game_config.g.dart` (üretilir). Test: `engine/tests/test_config.py`, `scripts/tests/test_sync_config.py`.

**Interfaces — Produces:** `GameConfig.data_base_url: str`, `GameConfig.data_public_key: str` (32 baytlık Ed25519 açık anahtarının base64'ü). Ayrıca Dart'ta `GameConfig.dataBaseUrl` ve `GameConfig.dataPublicKey`.

- [ ] Başarısız testler:
  - `_TYPES` dataclass alanlarından türer (#12): dataclass'a eklenen alan ek tanım istemez.
  - float alana tam sayı verilirse `float` döner (#13): `commission_rate: 1` → `1.0`, `type is float`.
  - `sync_config` bilinmeyen ya da eksik anahtarı reddeder (#14), çıkış 2.
  - Yeni iki alan yüklenir ve Dart'a yazılır.
  - `data_base_url` `https://` ile başlamazsa ya da `/` ile bitmezse `ValueError`.
  - `data_public_key` base64'ü 32 bayta açılmazsa `ValueError`.
- [ ] Uygula. `config/game.json` değerleri: `"data_base_url": "https://erenbag.github.io/stock-market-game/"`, `"data_public_key": "<Görev 7'de gerçek anahtar>"`. O zamana kadar testlerin geçmesi için yer tutucu, açıkça sahte bir anahtar kullanılır: `AAAA…` (32 sıfır baytın base64'ü). Görev 7 gerçek anahtarı yazar.
- [ ] Test, ruff, `sync_config --check`, `flutter analyze/test`. Commit: `refactor(config): derive types from dataclass and add data publishing keys`.

### Task 2: Manifest'te dosya özetleri ve imza (#48, motor tarafı)

**Files:** Create `engine/market_engine/signing.py`. Modify `publish.py`, `cli.py`. Test: `engine/tests/test_signing.py`, `test_publish.py`, `test_cli.py`.

**Interfaces — Produces:**
- `signing.key_from_text(text: str) -> Ed25519PrivateKey`. Girdi 32 baytın base64'üdür; geçersizse `UsageError` (mesajda değer yok).
- `signing.public_key_text(private) -> str`.
- `signing.sign(data: bytes, private) -> bytes`. Ham 64 baytlık imzayı döner.
- `signing.verify(data: bytes, sig: bytes, public_text: str) -> None`. Uymazsa `IntegrityError`.
- `publish.verify_site(out_dir: Path, public_text: str) -> dict` (manifest'i döner):
  - `manifest.sig` dosyasını doğrular.
  - `files` içindeki her yolun SHA-256 özetini doğrular.
  - Fazla ya da eksik dosyayı reddeder.
- Manifest'e eklenen alan: `"files": {"<rel path>": "<sha256 hex>", ...}`. Tüm `PUBLIC_FILES` (manifest hariç) ve listelenen tick dosyaları girer. `manifest.sig` = `base64(sign(manifest.json baytları))`.
- CLI: `SIGNING_KEY` ortam değişkeni, `genesis` ve `advance` için zorunlu. Yalnız `--dev` ile ve anahtar yoksa imzasız yazılır, uyarı verilir. Eksik ya da geçersiz anahtar: çıkış 2.

- [ ] Başarısız testler:
  - Sabit test anahtarı ile imzala, doğrula; tek bayt değişince `IntegrityError`.
  - `write_outputs` + imza sonrası `verify_site` geçer.
  - Bir dosyanın baytı değişince ya da dosya silinince `verify_site` hata verir.
  - Listede olmayan tick dosyası eklenince hata verir.
  - `files` kanonik JSON'da sıralıdır, iki kez çalıştırma aynı baytları üretir. Ed25519 deterministiktir, imza da aynı çıkar.
  - Altın test sabitleri değişmez (manifest dışı dosyalar aynı kalır).
  - `SIGNING_KEY` eksikse çıkış 2 ve mesajda anahtar değeri geçmez.
- [ ] Uygula. Mevcut "manifest en son yazılır" kuralı korunur: sıra dosyalar → `manifest.json` → `manifest.sig`. Okuyucu `manifest.sig`'i doğrulamadan manifest'e güvenmez.
- [ ] Test, ruff, kapsama. Commit: `feat(engine): add file hashes and Ed25519 signature to the manifest`.

### Task 3: Önceki yayını indirme (`fetch`)

**Files:** Create `engine/market_engine/fetch.py`. Modify `cli.py`. Test: `engine/tests/test_fetch.py` (yerel `http.server`, iş parçacığında; ağa çıkmaz).

**Interfaces — Produces:**
- `fetch.fetch_site(base_url: str, out_dir: Path, public_text: str, *, opener=urllib.request.urlopen, timeout_s: float = 30, retries: int = 3) -> dict`
- CLI: `python -m market_engine fetch --base-url URL --out DIR` (açık anahtar `config.data_public_key`'den; `--public-key` ile değiştirilebilir). Çıkışlar: 0 tamam; 3 ağ hatası, imza ya da özet hatası, 404; 2 argüman.
- Davranış:
  - `out_dir` boş değilse reddeder. Yarım indirmeye karışmasın diye çıkış 2 verir.
  - Önce geçici klasöre indirir. `verify_site` geçince klasörü `out_dir` adına taşır; yarım indirme hiç görünmez.
  - Yalnız `https://` adres kabul eder. Testte `--dev` ile `http://127.0.0.1` serbesttir.

- [ ] Başarısız testler:
  - Yerel sunucudan tam site indirilir ve `read_previous` ile okunur.
  - Değiştirilmiş dosya → çıkış 3, `out_dir` oluşmaz.
  - Eksik tick dosyası (404) → 3.
  - Ağ hatası 2 kez olur, 3. denemede geçer → başarı. Retries tükenirse 3.
  - Uçtan uca: `genesis` → `fetch` → `advance` → `fetch` → `advance`. Bu zincir, aynı `--now` değerleriyle doğrudan iki `advance`'ın ürettiği dosyalarla bayt bayt aynıdır.
  - Yayın durumun önündeyse `advance` başarılı olur (Review Focus 1).
- [ ] Uygula, test, ruff. Commit: `feat(engine): fetch and verify the previously published site`.

### Task 4: `publish` ve `genesis` workflow'ları (#22, #23, #24)

**Files:** Create `.github/workflows/publish.yml`, `.github/workflows/genesis.yml`, `engine/tests/test_workflows.py` (YAML kural testleri; `pyyaml` geliştirme bağımlılığı olur).

**Kararlar:**
- `publish.yml`, tetikleyiciler: `schedule: "17 */6 * * *"` ve `workflow_dispatch`. Yapı:
  - `concurrency: {group: publish, cancel-in-progress: false}`.
  - Tek iş. `if: github.ref == 'refs/heads/main'`.
  - İzinler: `contents: write` (yalnız `engine-state`'e push için), `pages: write`, `id-token: write`.
  - Ortam: `github-pages`.
- `publish.yml` adımları:
  1. `main`'i checkout et.
  2. `engine-state` dalını `state-repo/` altına checkout et.
  3. `pip install -e ./engine`. Düzenlenebilir kurulum gerekir, çünkü `config.py` ayar dosyasını repo kökünden okur.
  4. `fetch --out site`.
  5. `advance --out site --state state-repo/state/engine.state.enc`.
  6. `verify_site` ile kendi çıktısını doğrula (`python -m market_engine verify --out site`).
  7. `upload-pages-artifact` + `deploy-pages`.
  8. Ancak bundan sonra durumu commit'le ve `engine-state`'e push et. Commit mesajı: `state: advance to <t> [skip ci]`, yazar `github-actions[bot]`. Durum değişmediyse commit atlanır.
- `genesis.yml`: yalnız `workflow_dispatch`, girdiler `launch` (ISO) ve `confirm` (`GENESIS` yazılmalı).
  - `engine-state`'te durum varsa reddeder. Üzerine yazmak için girdi `force=true` ve `confirm=GENESIS-FORCE` istenir.
  - `engine-state` dalı yoksa yetim dal olarak oluşturur.
  - Sonra `publish` ile aynı dağıtım ve commit sırasını izler.
- Ortak adımlar tekrar yazılmaz. `scripts/publish_step.sh` yerine iki workflow aynı Python komutlarını çağırır. YAML'da yalnız sıra durur.
- `test_workflows.py` her workflow dosyası için şunları denetler:
  - Her `uses` 40 haneli SHA'ya sabit ve yorumunda sürüm var.
  - Üst düzey `permissions` var.
  - `pull_request` tetikleyicisi olan workflow'da `secrets.` geçmiyor.
  - `publish`/`genesis` içinde dağıtım adımı durum commit adımından önce geliyor.
  - `concurrency` grubu `publish`.
  - Cron değeri plandaki ile aynı.
  - Gizli bilgiler `env:` dışında (örneğin `run:` satırında `${{ secrets` ile) kullanılmıyor.

- [ ] Başarısız testler (`test_workflows.py`), sonra YAML'lar. Gerçek çalıştırma Görev 7'dedir.
- [ ] Commit: `feat(pipeline): add scheduled publish and manual genesis workflows`.

### Task 5: İzleme ve otomatik issue (#25, #49)

**Files:** Create `engine/market_engine/health.py`, `.github/workflows/health.yml`. Modify `cli.py`, `publish.yml`, `README.md` (rozet). Test: `engine/tests/test_health.py`, `test_workflows.py`.

**Interfaces:** `python -m market_engine check --base-url URL [--max-age-hours 8] [--now ISO]`. Manifest'i indirir, imzayı doğrular, yaşı denetler. Çıkışlar: 0 taze; 4 bayat (eşik aşıldı); 3 erişilemez ya da imza bozuk.

**Kararlar:**
- `health.yml` tetikleyicileri: `schedule: "47 */2 * * *"` ve `workflow_dispatch`. İzinler: `contents: read`, `issues: write`. Gizli bilgi kullanmaz.
- `health.yml` başarısız olursa ya da `publish` başarısız olursa bir son adım çalışır (`if: failure()`). Bu adım `incident` etiketli tek bir açık issue tutar: yoksa açar, varsa yorum ekler. Tazelik geri gelince kapatır. Aynı olay için ikinci issue açılmaz.
- README'ye `health` workflow rozeti eklenir.

- [ ] Başarısız testler:
  - 7 sa 59 dk eski manifest → 0; 8 sa 1 dk → 4.
  - İmza bozuk → 3; 404 → 3.
  - `test_workflows.py`: issue adımı `if: failure()` ile korunuyor ve izin yalnız `issues: write`.
  - Issue tekilleştirme mantığı küçük bir Python fonksiyonudur (`health.incident_action(open_issues, healthy) -> "open"|"comment"|"close"|"none"`) ve tablo testiyle sınanır. Workflow bu kararı `gh issue` ile uygular.
- [ ] Commit: `feat(pipeline): add freshness check and incident issues`.

### Task 6: Yedek ve geri yükleme denemesi (#50)

**Files:** Create `engine/market_engine/drill.py`, `.github/workflows/restore-drill.yml`. Test: `engine/tests/test_drill.py`.

**Kararlar:**
- **Yedek:** `engine-state` dalının commit geçmişi. Her çalışma bir commit'tir, dosya küçüktür. Dal korumasıyla bu dalda zorla push ve silme kapatılır, ama Actions push'u açık kalır.
- **Deneme:** `python -m market_engine drill --state <eski durum> --site <canlı site klasörü>`. Eski durumdan `advance` ile yeniden üretir. Canlı sitedeki ortak tick pencereleri bayt bayt aynı olmalıdır; değilse çıkış 5.
- `restore-drill.yml` tetikleyicileri: `workflow_dispatch` (girdi: kaç commit geriden, varsayılan 4 yani 1 gün) ve ayda bir `schedule`. Hiçbir şey yazmaz: izin `contents: read`, Pages ya da durum değişmez.

- [ ] Başarısız testler:
  - Geçici klasörde `genesis` + 4 `advance`. 1. durumdan drill → 0.
  - Canlı bir tick dosyası değiştirilince → 5.
  - Yanlış tohum → 3.
- [ ] Commit: `feat(pipeline): add restore drill against the live site`.

### Task 7: Gizli bilgiler, Pages ve ilk yayın (canlıya alma)

**Files:** Create `scripts/new_secrets.py`. Modify `config/game.json` (gerçek açık anahtar) ve üretilen Dart. Test: `scripts/tests/test_new_secrets.py`.

**Kararlar:**
- `scripts/new_secrets.py` uygulama kodu değildir, tohum ve anahtar üretir:
  - `MARKET_SEED`: 32 rastgele baytın hex'i.
  - `STATE_KEY`: 32 baytın base64'ü.
  - `SIGNING_KEY`: Ed25519 özel anahtarının 32 baytlık base64'ü.
  - Açık anahtar.
- Betik her gizli değeri `gh secret set NAME` çağrısına **stdin'den** verir; değerler komut satırına ve dosyaya düşmez. Bunlar ekrana bir kez, kullanıcının parola yöneticisine kaydetmesi için yazılır. Açık anahtar `config/game.json`'a yazılır.
- Betiği **kullanıcı kendi terminalinde** çalıştırır, ben çıktısını okumam. Testte `gh` çağrısı sahte bir çalıştırıcıyla yakalanır; değerin argv'de olmadığı doğrulanır.
- Benim adımlarım (rutin GitHub ayarı):
  - Pages kaynağını "GitHub Actions" yap.
  - `engine-state` dalı oluşunca koruma ekle (zorla push ve silme kapalı).
  - Sonra `genesis` workflow'unu tetikle (`launch` = bir sonraki 00/06/12/18 UTC), ardından `publish`'i elle tetikle.
- Doğrulama:
  - `check` 0 döner.
  - Pages'teki `manifest.json` indirilir, imzası yerel olarak doğrulanır.
  - İki ardışık çalışmanın ortak pencereleri aynıdır.
  - `restore-drill` elle tetiklenir ve geçer.
  - Bunlar fazın çıkış kapısıdır.

- [ ] Commit: `chore(pipeline): add secret bootstrap script and real public key`.

### Task 8: Runbook (#51)

**Files:** Create `docs/runbook.md`. Modify `docs/plan.md` (3.x maddelerini işaretle), `CLAUDE.md` (Komutlar: `fetch`, `verify`, `check`, `drill`; Durum).

**İçerik (karar):** her olay için belirti → teşhis komutu → düzeltme → doğrulama, sayfanın yarısı kadar:
- Yayın durdu, `incident` issue açıldı.
- Çıkış 3: yayın durumun gerisinde. Düzeltme: durumu `engine-state` geçmişinden bir önceki commit'e al ya da son yayını yeniden dağıt.
- İmza hatası.
- Zamanlama kapandı (60 gün kuralı).
- `STATE_KEY` ya da tohum kayboldu: kurtarılamaz, `genesis --force` gerekir ve yeni piyasa başlar.
- `SIGNING_KEY` sızdı: yeni anahtar üret, `data_public_key`'i güncelle, uygulama sürümü çıkar.

Görev 7'deki deneme sonrası en az iki madde gerçekten uygulanır: çıkış 3 kurtarması ve imza hatası.

- [ ] Commit: `docs: add publish pipeline runbook`.

### Task 9: CI devirleri (#11, #15, #16, #17, #18)

**Files:** Modify `.github/workflows/ci.yml`. Create `app/test/locale_en_test.dart`. Modify `CLAUDE.md` (gerekirse).

**Kararlar:**
- #17: `push` yalnız `main` için, `pull_request` her dal için. Böylece PR dalları iki kez çalışmaz. Dal korumasındaki `engine`/`app` adları değişmez.
- #18: `setup-python` ile `cache: pip`; Flutter eylemi ile `cache: true`.
- #15: `flutter gen-l10n` sonra `git diff --exit-code`.
- #16: `en` yerelinde başlık widget testi.
- #11: altın testleri `windows-latest` üzerinde de çalıştıran ayrı `engine-windows` işi: yalnız `test_golden.py`, zorunlu kontrol değil.

- [ ] Başarısız test (#16 widget testi; #15 için önce bilinçli bayat dosyayla CI adımının yakaladığı yerelde gösterilir), sonra uygulama.
- [ ] Commit'ler, her issue kendi commit'inde: `ci: ...`, `test(app): ...`.

### Task 10: Faz sonu

- [ ] Bütün dal incelemesi; tam doğrulama (pytest + kapsama, ruff, sync --check, flutter analyze/test) ve canlı `check`/`drill` çıktısı.
- [ ] `CHANGELOG.md`'de `[engine-v0.3.0]`; `CLAUDE.md` Durum.
- [ ] Faz 3 güvenlik maddeleri `guvenlik.md`'de işaretlenir: STRIDE "Yayın dosyaları" satırı imzaya göre güncellenir.
- [ ] Backlog gözden geçirilir. PR açılır (`Closes` #11–#18, #22–#25, #48 motor tarafı kısmen, #49–#51). Etiket birleştirmeden sonra atılır.

---

## Bu fazın dışında

- Uygulamada imza doğrulaması ve indirme (Faz 4, #48'in uygulama kısmı).
- Supabase (Faz 7).
- Fiyat etkisi (2. aşama).

## Kullanıcıdan gerekenler

1. Bu planın onayı.
2. Görev 7'de, kendi terminalinde tek komut: `engine/.venv/Scripts/python scripts/new_secrets.py`. Ardından ekrana yazılan üç değerin parola yöneticisine kaydedilmesi.
