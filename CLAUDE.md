# CLAUDE.md

## Proje
Kurgusal borsada oynayarak borsa öğreten, dikey ekranlı mobil oyun (Flutter + Python fiyat motoru).
Tasarımın tamamı: `docs/tasarim.md` (onaylı; çelişkide esas odur, kullanıcıya sor). Plan: `docs/plan.md`.
Oyun adı geçicidir (`borsa-oyunu`); ad ve açık kararlar yalnızca `config/game.json` içinde durur.

## Kurallar
- Konuşma Türkçe; kod, yorum ve commit mesajları İngilizce.
- İki dile hazır: ekran metni koda gömülmez (ARB dosyaları); motor görünen metin üretmez, haberleri `template_id` + `params` olarak yazar; dersler dil başına ayrı dosyada. İlk sürüm Türkçe.
- Gerçek şirket adı, gerçek veri, yatırım tavsiyesi ve şans kutusu yok; mümkün olduğunca az kişisel veri.
- Fiyat hesabı yalnızca Python motorunda (`engine/`) yapılır; uygulama (`app/`) sadece hazır dosyaları okuyup gösterir.
- Motor tohumlu ve deterministik olmalı; her değişiklikte test yazılır ve çalıştırılır (TDD).
- Fiyat etkisi 2. aşamadır, ama motorun yapısı bunu sonradan eklemeye uygun kurulur.
- Açık kararlar için `config/game.json`'daki geçici değerleri kullan (başlangıç parası 100.000 TL, komisyon binde 1); karar gerekirse sor.
- Gizli bilgi (fiyat tohumu, şifreleme anahtarı, Supabase service_role anahtarı, imza anahtarı) asla commit edilmez; GitHub Secrets kullanılır.
- İlk sürümde sürekli açık sunucu yok: zamanlanmış GitHub Actions motoru çalıştırır, 12 saatlik dosyaları ücretsiz barındırmaya yükler.

## Çalışma şekli
- Fazlara sırayla git (`docs/plan.md`). Her faza başlamadan önce o fazın ayrıntılı planını
  `docs/superpowers/plans/` altına yaz ve onay iste. Onaysız ürün kodu yazma.
- Her faz ayrı dalda/worktree'de (`phase-N-<ad>`); faz sonunda çalışan, denenebilir bir şey olur.
- Faz sonunda: kod incelemesi, doğrulama (testlerin çıktısıyla), dalı bitirme.
- Yöntem: Kanban, test-önce, kısa dal + PR; ayrıntı `docs/surec.md`.
- Kapsam kuralı: yeni fikir koda girmez, `idea` etiketiyle backlog'a yazılır; faza almayı kullanıcı seçer.
- Test-önce ve RED kanıtı: `docs/surec.md`.
- Bir iş "Bitti" sayılmadan önce `docs/surec.md` > Bitti tanımı maddeleri tek tek doğrulanır.

## Güvenlik
Ayrıntı ve tehdit modeli: `docs/guvenlik.md`; bildirim yolu: `SECURITY.md`.
- `main` korumalıdır: PR ve yeşil `engine`/`app` kontrolleri şart; doğrudan push yok (çalışma kuralı; yönetici muaf: `enforce_admins` kapalı, tek geliştirici kilitlenmesin).
- Workflow'larda her `uses:` tam commit SHA'sına sabit (yorumda sürüm); `permissions` en az, `pull_request`'te secrets yok. Güncellemeyi Dependabot önerir.
- Uygulamada yalnız `anon` anahtarı; `service_role`, tohum, `STATE_KEY` ve imza anahtarı asla commit edilmez.
- Faz planına o fazın MASVS-L1 maddeleri (`docs/guvenlik.md`) kontrol listesi olarak girer.
- Yayın hattı bozulursa: `docs/runbook.md` (olay, imza, kayıp secret, geri yükleme).

## Komutlar
Depo kökünden, Git Bash'te çalıştır. Python için `engine/.venv` kullanılır; Flutter PATH'te değildir, tam yolla çağrılır.
- Motor testleri: `engine/.venv/Scripts/python -m pytest engine/tests scripts/tests -n 6 --dist loadfile` (paralel; tek test için `-n` verme)
- Kapsama (motor): `engine/.venv/Scripts/python -m pytest engine/tests scripts/tests -n 6 --dist loadfile --cov=market_engine --cov-report=term-missing` (CI eşiği `--cov-fail-under=96`)
- Lint: `engine/.venv/Scripts/python -m ruff check engine scripts`
- Config'ten uygulamayı üret: `engine/.venv/Scripts/python scripts/sync_config.py` (CI'daki denetim: `--check`)
- Uygulama (`app/` içinde): `/c/dev/flutter/bin/flutter pub get`, `/c/dev/flutter/bin/flutter analyze`, `/c/dev/flutter/bin/flutter test`
- Kapsama (para kodu): `app/` içinde `/c/dev/flutter/bin/flutter test --coverage`, sonra depo kökünde `engine/.venv/Scripts/python scripts/check_dart_coverage.py` (`lib/domain/` ve `lib/data/ledger/` ayrı eşikle; eşikler betikte)
- l10n denetimi (`app/` içinde): `/c/dev/flutter/bin/flutter gen-l10n` sonra `git add -N lib/l10n && git diff --exit-code` (üretilen dosyalar commit'li ve güncel olmalı)
- Drift üretimi ve denetimi (`app/` içinde, `ledger.drift` ya da veritabanı sınıfı değişince): `/c/dev/flutter/bin/dart run build_runner build`, `/c/dev/flutter/bin/dart run drift_dev schema dump lib/data/ledger/ledger_database.dart drift_schemas/`, `/c/dev/flutter/bin/dart run drift_dev schema generate drift_schemas/ test/generated/ledger_schemas/`, sonra `git add -N lib/data/ledger drift_schemas test/generated && git diff --exit-code`
- Kapsama (uygulama, para kodu): `app/` içinde `/c/dev/flutter/bin/flutter test --coverage`, sonra depo kökünden `engine/.venv/Scripts/python scripts/check_dart_coverage.py` (eşik: `lib/domain/` %96, `lib/data/ledger/` %95)
- drift kodunu ve şema dökümünü üret (`app/` içinde; `ledger.drift` ya da `ledger_database.dart` değişince): `/c/dev/flutter/bin/dart run build_runner build` sonra `/c/dev/flutter/bin/dart run drift_dev schema dump lib/data/ledger/ledger_database.dart drift_schemas/` ve `/c/dev/flutter/bin/dart run drift_dev schema generate drift_schemas/ test/generated/ledger_schemas/` (hepsi commit'li ve güncel olmalı; `ledger.drift` metni `docs/veri-modeli.md` §4 ile aynı kalır)
- CI (`.github/workflows/ci.yml`) aynı komutları `main`'e push'ta ve her pull request'te çalıştırır.
- Motoru yerelde çalıştırma (deneme tohumu, şifresiz durum; `engine/out` ve `engine/state` git'e girmez; durum dosyası yayımlanan `--out` klasörünün içinde olamaz):
  `MARKET_SEED=local-dev-seed-0001 engine/.venv/Scripts/python -m market_engine genesis --dev --no-encrypt --out engine/out --state engine/state/state.json --launch 2027-01-01T00:00:00Z`
  ardından `MARKET_SEED=local-dev-seed-0001 engine/.venv/Scripts/python -m market_engine advance --dev --no-encrypt --out engine/out --state engine/state/state.json --now 2027-01-01T06:30:00Z`
  (`--now` verilmezse şu anki UTC saati). Gerçekte `--dev --no-encrypt` yerine `STATE_KEY` (32 baytın base64'ü) verilir.
  `genesis` mevcut durum dosyasının üzerine yazmaz (`--force`); `--history-days N` geçmişi kısaltır (varsayılan 365).
  Çıkış kodları: 0 tamam, 2 eksik/geçersiz ortam değişkeni veya argüman, `--now` son yayından önce, geçiş anı pencere başında değil ya da sırası artan değil, 3 durum ya da önceki çıktı okunamıyor, `MARKET_SEED` durumun tohumuyla uyuşmuyor, `--out` durumun gerisinde, site erişilemez ya da imza/özet bozuk, durum bir geçişi kayıtsız aşmış, yeniden üretilen veri yayımlanandan farklı, yayımlanmış pencere eksik, çizelgede bilinmeyen model; 4 yayın bayat (`check`); 5 geri yükleme denemesi tutmadı (`drill`).
  Durum dosyası sürüm 3'tür (tohum parmak izi ve geçilen haber modelleri, `news_models`); sürüm 2 okunur ve sonraki `advance`'te 3 yazılır. Sürüm 1 yerel durum için `genesis --force` yeniden çalıştırılır.
- Yayın hattı komutları (imza anahtarı yalnız `advance`/`genesis` için; diğerleri açık anahtarı `config/game.json`'dan ya da `--public-key`'den alır, yerel `http://127.0.0.1` için `--dev`):
  - `verify --out DIR`: yayın klasörünün imzası, dosya özetleri ve dosya kümesi.
  - `fetch [--base-url URL] --out DIR`: canlı siteyi indirir, doğrular, boş klasöre yerleştirir.
  - `check [--base-url URL] [--max-age-hours 8] [--now ISO] [--github-output FILE]`: yalnız manifest + imza; 8 saatten eskiyse 4; `generated_at_ms=N` yazar.
  - `incident --healthy true|false --open-issues FILE [--generated-at-ms N]`: `incident` issue'su için karar (`open`/`comment N`/`close N...`/`none`); yalnız son hatadan sonra üretilmiş veri kapatır; `scripts/incident.sh` uygular.
  - `drill --state ESKI_DURUM --site CANLI_SITE [--head-state SON_DURUM]`: son durum verilirse o zamana kadar yeniden üretilen durum onunla aynı olmalı; eski durumdan ortak tick pencerelerini bellekte yeniden üretip canlı dosyalarla bayt bayt karşılaştırır (yalnız tick); `MARKET_SEED` + `STATE_KEY` ister, imzalamaz ve dosya yazmaz.

## Durum
- 2026-12-15: Repo düzeni, README, lisans, plan yazıldı. Açık sorular kararlaştırıldı (`docs/plan.md` > Kararlar).
- 2026-12-15: Faz 1 (kurulum) `worktree-phase-1-setup` dalında tamamlandı: yerelde 18 Python testi, ruff, sync --check, flutter analyze/test ve debug APK temiz. GitHub CI yeşil (PR #1); Pixel 7 emülatöründe (API 37) dikey açılış ve yatay zorlamada dikey kalma doğrulandı.
- Repo: https://github.com/erenbag/stock-market-game (public, MIT). Paket kimliği: `io.github.erenbag.stockgame`. Oyun adı ayrıca belirlenecek.
- Flutter SDK: `C:\dev\flutter` (3.50.3 stable). Android SDK `%LOCALAPPDATA%\Android\sdk` (NDK 28.2, platform 36).
- Tek geliştirici; Figma bağlı (ekranlar Faz 4 kodundan önce Figma'da netleşir).
- 2026-12-15: Faz 2 (fiyat motoru) `worktree-phase-2-engine` dalında tamamlandı: tohumlu, deterministik motor (sayaç tabanlı RNG, 20 şirket/5 sektör/7 fon, kesin OU fiyat modeli, haberler, bilanço ve temettü, fon NAV'ları), 1 yıllık geçmiş ve mumlar, şifreli durum ile kesintisiz devam, şema v1 dosyaları ve `genesis`/`advance` CLI. Yerelde 141 Python testi (50 tohum × 1 yıl ve altın test dahil) ve ruff temiz. Çıktı sözleşmesi ve Faz 3 notları: `docs/plan.md` > Çıktı dosyaları.
- 2026-12-16: Faz 2b (süreç, kalite, güvenlik) `worktree-phase-2b-process` dalında: `docs/` altında süreç, gereksinimler, mimari+ADR, veri modeli (taslak), test stratejisi, güvenlik; kapsama eşiği, Dependabot ve sabitlenmiş Actions; ana plana faz kapıları ve risk kaydı eklendi.
- Backlog GitHub'da: #3-#11 Faz 2'nin ertelenen motor işleri (#11 artık Faz 3'te), #12-#18 Faz 3'e devreden Faz 1 küçükleri, #19-#21 açık kararlar, #22-#46 faz ana işleri, #47 sıfır temettü hatası, #48 imzalı dosyalar, #49-#57 işletme işleri. Kanban panosu: https://github.com/users/erenbag/projects/2 (Backlog / Hazır / Yapılıyor ≤2 / İncelemede / Bitti).
- 2026-12-17: Faz 3 (yayın hattı) `worktree-phase-3-pipeline` dalında tamamlandı: imzalı yayın hattı, fetch/verify/check/drill, 4 workflow, runbook ve secret betiği; 436 geçti / 1 atlandı, kapsama %98,19; secret'lar `github-pages` environment secret'ı olarak yüklendi. Birleştirmeden sonra: genesis, publish, check, drill, `engine-state` koruması (runbook 14).
- 2026-12-17: Canlıya alındı (runbook 14): lansman 2026-12-17T18:00Z; genesis, ilk publish, `check`, `drill` (commits_back=1) ve health yeşil; `engine-state` ruleset ile korunuyor (silme ve force push kapalı). İlk genesis deploy-pages yarışına takıldı (actions/deploy-pages#451); publish/genesis artık dağıtımı bir kez yeniden dener. NFR-04: ilk indirme 815 KiB.
- 2026-12-18: Faz 4 (Flutter iskeleti) `worktree-phase-4-app` dalında tamamlandı: imzalı veri doğrulayan (Ed25519 + SHA-256 + yol izin listesi) ve atomik diske önbellekleyen `MarketRepository`, HTTP `Date`'ten `ServerClock`, saf Dart `MarketPlayback` ve grafik serisi (21:00 UTC piyasa günü; motorda günlük mumlar buna hizalandı), ofis/monitör/hisse/profil ekranları, çevrimdışı devam ve "veri güncel değil" bandı, erişilebilirlik testleri ve TalkBack listesi, ADR-0010 (çökme raporu yalnızca Play vitals), uygulama `0.2.0+2`. Samsung Galaxy A36 5G'de ölçüldü: NFR-01 427 ms, NFR-02 480 ms (ortanca), NFR-04 1.035.986 B; yerelde 213 Flutter testi, analyze ve l10n denetimi temiz, sürüm APK'sı derlendi (#26-#30, #48, #52, #53, #57).
- 2026-12-23: Faz 5 (işlem) `worktree-phase-5-trading` dalında (PR #80): cihazda SQLite defteri (drift; yalnız eklenen tablolar, tetikleyiciler, A-1…A-13 denetimleri, göç öncesi yedek), tamsayı kuruş hesabı, hisse AL/SAT, zarar kes, bir sonraki günlük fiyattan fon emri (ADR-0011), temettü, uygulama kapalıyken olanların zaman sırasıyla uygulanması (`AccountController`), portföy ve son 20 hareket; Android yedeği kapalı; motor temettüyü 400 gün tutar (#47); uygulama `0.3.0+3` (#31-#37). Para kurallarında elle mutasyon denemesi: 94 mutanttan 89'u yakalandı, kalan 5'in 4'ü için test eklendi, 1'i eşdeğer; hata bulunmadı. Faz 5 ekran çizimleri kullanıcı onayı bekliyor (`docs/tasarim-ekranlar.md`).
