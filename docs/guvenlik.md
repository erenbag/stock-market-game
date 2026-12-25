# Güvenlik

Tehdit modeli, faz bazında güvenlik kontrolleri ve gizli bilgi envanteri. Açık bildirim yolu: [`SECURITY.md`](../SECURITY.md).
İlgili: kararlar [`docs/adr/`](adr/), veri modeli ve RLS kuralları [`veri-modeli.md`](veri-modeli.md), test yaklaşımı [`test-stratejisi.md`](test-stratejisi.md).

## Tehdit modeli (STRIDE)

| Bileşen | Tehdit | Önlem | Faz |
| --- | --- | --- | --- |
| Motor (GitHub Actions) | Spoofing/Elevation: ele geçirilmiş action ya da PR'dan secrets sızması | Action'lar commit SHA'sına sabit; `permissions` en az; `pull_request`'te secrets yok; Dependabot | 2b, 3 |
| Şifreli durum (repoda) | Information disclosure: tohum/durum okunur | AES-GCM şifreli durum, anahtar yalnız `STATE_KEY` secret'ında, durum dosyası yayınlanmaz ([ADR-0003](adr/0003-encrypted-state-in-repo.md)) | 2, 3 |
| Şifreli durum | Tampering: durum bozulur/geri sarılır | Sürüm ve tohum parmak izi denetimi; `--out` durumun gerisindeyse motor durur | 2 |
| Yayın dosyaları (Pages) | Tampering: dosya değiştirilir | `manifest.json`'un ham baytları üzerinde Ed25519 imzası (`manifest.sig`) ve dosya başına SHA-256 (`manifest.files`); `fetch`, `verify` ve `check` doğrular. Uygulama da aynı kuralları uygular (Faz 4, [#48](https://github.com/erenbag/stock-market-game/issues/48)): imza, dosya özetleri ve yol izin listesi doğrulanmadan veri önbelleğe girmez; yalnız bu süreçte doğrulanıp yüklenmiş manifest ve imzayla bayt bayt aynı yanıt yeniden doğrulanmaz (#72); yüklü veriden eski imzalı manifest kabul edilmez; doğrulama başarısızsa önceki veriyle devam eder, çökmez | 3, 4 |
| Yayın dosyaları | Information disclosure: gelecek fiyat okunabilir | Gelecek veri yayınlanan dosyalardadır; istemci sunucu saatiyle düzeltilmiş zamana göre kırpar ([ADR-0006](adr/0006-future-data-in-files-client-clips.md), `plan.md` Kararlar #3). Kabul edilmiş risk: tek oyunculu oyunda yalnızca oyuncunun kendini etkiler; ligler gelince yeni ADR gerekir | 2, 3 |
| Uygulama + yerel SQLite | Tampering/Info: cihazdaki ilerleme değiştirilir | Yalnızca oyun ilerlemesi, kişisel veri yok; dosya uygulamanın özel klasöründe ve Android yedeği dışında ([Yedekleme](#yedekleme-faz-5)). Defter yalnız eklenir, tetikleyiciler ve A-1…A-14 denetimleri hatayı yakalar ama kasıtlı değişikliğe karşı koruma değildir; yerel hile yalnızca tek oyunculu oyunu etkiler (kabul edilmiş risk, `mimari.md`'deki gibi); ligler/sıralama eklenirse yeni ADR gerekir | 5, 7 |
| Uygulama ağı | Man-in-the-middle | Yalnızca HTTPS, sertifika denetimi kapatılmaz | 4 |
| Supabase (Faz 7) | Elevation/Info: başkasının verisine erişim | RLS her tabloda açık ve testli; uygulamada yalnız `anon` anahtarı | 7 |
| Tüm bileşenler | Denial of service | Statik dosya sunumu, sürekli açık sunucu yok; Actions zamanlaması bozulursa istemci son geçerli dosyayı kullanır | 3, 4 |

## OWASP MASVS-L1 kontrol listesi (Dart için CodeQL yok, elle denetlenir)

- [x] **Faz 4 (ağ):** yalnızca HTTPS; sertifika/hostname denetimi açık; indirilen dosya şema sürümüyle doğrulanır, bozuksa çökmeden önceki veriye dönülür.
- [x] **Faz 4 (platform):** gereksiz izin yok; hata/günlük çıktısında gizli bilgi yok; derlemede hata ayıklama kapalı.
- [ ] **Faz 5 (depolama):** yerel veritabanı kişisel veri tutmaz; yedekleme kuralı yazılı. Ayrıntı:
  - [x] Defter (`ledger.sqlite`) uygulamanın özel klasöründedir (`main.dart`: `getApplicationSupportDirectory`); dış depolama kullanılmaz.
  - [x] Kişisel veri yok: `install_id` rastgele UUID v4'tür (`ledger/schema_test.dart::install ids are random version 4 UUIDs`) ve yalnız defterde durur; istekler yalnız `User-Agent: stockgame/<sürüm>` ekler (`market_repository.dart`).
  - [x] Yedekleme kuralı yazılı ve manifestte uygulanmış (`platform_config_test.dart`; aşağıdaki bölüm).
  - [x] Yedek kapalı: emülatörde (API 37, 2026-12-23) `bmgr backupnow` "Backup is not allowed" yanıtını verdi ve kurulu uygulamada `ALLOW_BACKUP` bayrağı yok (0.2.0'da vardı).
  - [ ] Cihazdan cihaza gerçek bir aktarımdan sonra defterin gelmediği telefonda denenmedi.
  - [x] Günlükte bakiye, işlem ya da `install_id` yok. `print` yalnız debug derlemesinde indirilen bayt sayısını yazar; drift'in sorgu günlüğü kapalıdır. Beklenmeyen bir defter hatası cihaz günlüğüne yalnız `AccountController._report` üzerinden gider; `ledgerErrorForLog` hata kodunu ve `?` işaretli SQL metnini bırakır, parametreleri atar (`ledger/schema_test.dart`, grup `an error for the device log`; `account_controller_test.dart::a constraint failure inside an order is reported`, `::a failure of the first opening is reported without the install id`, `::a failure to close is reported without the values too`). Emülatör denemesinde uygulamanın günlük satırlarında bakiye ya da `install_id` görülmedi.
  - [x] SQL parametrelidir; dosyadan gelen kimlikler sorguya metin olarak eklenmez (`ledger_rows.dart`, `ledger_store.dart`, `ledger_catch_up.dart`). Metne eklenen tek değer uygulamanın kendi şema sürümüdür (`PRAGMA user_version`).
  - [x] Göç yedeği aynı klasöre yazılır ve başarılı açılıştan ve temiz denetimden sonra silinir (`migration_test.dart`, grup `T-16`; Faz 6). Defteri kaybolmuş bir yedek `ledger.sqlite.lost-v<sürüm>` adıyla aynı klasörde kalır.
  - [x] Yeni izin ve dışa açık bileşen yok (`platform_config_test.dart::only the INTERNET permission is requested`; manifestte yalnız yedekleme öznitelikleri eklendi).
  - [x] Yeni bağımlılıklar `pubspec.lock`'ta sabit; `sqlite3` paketi indirdiği ikiliyi kendi içindeki SHA-256 listesiyle karşılaştırır (paketin build hook'u).
- [ ] **Faz 6 (ilerleme, haber, ders):** ayrıntı:
  - [x] v1 → v2 göçünün yedeği uygulamanın özel klasöründedir; başarılı açılıştan ve temiz denetimden sonra silinir, denetim bulgu verirse kalır (`migration_test.dart`, grup `v1 to v2`).
  - [x] Yeni izin, ağ adresi, paket ya da dışa açık bileşen yok: `pubspec.lock` ve `app/android/` Faz 5'e göre değişmedi, `pubspec.yaml`'a yalnız ders klasörü eklendi (`platform_config_test.dart::only the INTERNET permission is requested`).
  - [x] İlerleme kaydında kişisel veri yok: seviye, ders, pop-up ve görüldü işaretleri; zamanlar piyasa zamanıdır ([`veri-modeli.md`](veri-modeli.md) §4).
  - [x] Günlükte seviye, ders ya da bakiye yok: hatalar değerleri atılarak yazılır (`account_controller_test.dart::a bug in storing a mark is reported without its values`), göç denetimi yalnız kod yazar (`::audit findings are reported once per start and trading goes on`).
  - [x] Haberdeki kimlikler yalnız düz metin olarak gösterilir; bilinmeyen şirketin haberi hiçbir ekran açmaz (`news_test.dart::unknown templates, companies, sectors and kinds`). Görüldü işareti SQL'e parametreyle yazılır (`ledger_rows.dart`).
  - [ ] Göç, Faz 5 sürümünün üstüne kurulumla telefonda denenmedi.
  - Kabul edilmiş risk: dosyayı kök erişimiyle değiştiren oyuncu kendi seviyesini yükseltebilir (yukarıdaki yerel SQLite satırı).
- [ ] **Faz 7, ilk mağaza sürümü (hesapsız):** Play App Signing; gizlilik politikası; yaş 13+; sunucuya oyuncu verisi gitmez.
- [ ] **Faz 7, hesaplı sürüm (Bölüm C):** RLS testleri geçer; `service_role` uygulamada yok; hesap ve veri silme, KVKK/GDPR aydınlatması.

## Yedekleme (Faz 5)

Android bulut yedeği ve cihazlar arası aktarım **kapalıdır** ve kapalı kalır (Faz 7 planında yeniden değerlendirildi, 2026-12-25): `AndroidManifest.xml` içinde `android:allowBackup="false"` ve `res/xml/data_extraction_rules.xml` (`cloud-backup` ve `device-transfer` için bütün alanlar dışarıda). `allowBackup` tek başına bazı Android 12+ üreticilerinde cihazdan cihaza aktarımı durdurmaz; kural dosyası bunun içindir. `app/test/platform_config_test.dart` denetler.

- **Neden:** WAL kipindeki veritabanının dosya yedeği yarım kopya verebilir. Ayrıca oyun verisi telefondan yalnız oyuncunun kendi açtığı hesapla çıkar ([ADR-0013](adr/0013-guest-without-server-identity.md)).
- **Bedeli:** telefon değişince ya da uygulama silinince ilerleme taşınmaz. İlk mağaza sürümünde hesap olmadığından oyuncuya bunu ilk işlemden sonra bir kez uygulama söyler, Profil'de de kalıcı yazar (FR-13). Hesaplı sürüm (Faz 7, Bölüm C) ilerlemeyi defterin denetlenmiş bir kopyasıyla taşır; Android yedeği o zaman da kapalıdır.

## Depo ve CI

- [x] **Faz 3:** iş bazında en az `permissions`; secrets yalnızca gereken adımda; deploy yalnızca `main`'den; durum dosyası yayınlanmaz.
- Sabitlenen action'lar eski ana sürümlerde; Dependabot ana sürüm yükseltmelerini önerir, tek tek incelenir.

## Gizli bilgiler

| Gizli bilgi | Nerede durur | Notu |
| --- | --- | --- |
| `MARKET_SEED` | GitHub Actions secret | Fiyat tohumu; repoya ve loglara girmez |
| `STATE_KEY` | GitHub Actions secret | 32 baytın base64'ü; durumu şifreler |
| Supabase `service_role` | Yalnız sunucu tarafı secret (Faz 7) | Uygulamaya ve repoya asla girmez; uygulamada `anon` anahtarı |
| Play imza anahtarı | Play App Signing (Google) | Oyuncuya giden paketi Google bununla imzalar |
| Yükleme anahtarı ve parolası | Kullanıcının bilgisayarında, depo dışında; yedeği iki ayrı yerde | Play'e yüklenen `.aab` bununla imzalanır (aşağıdaki bölüm) |

Gizli bilgi taraması ve push koruması GitHub'da açıktır; dokümanlardaki örnek değerler açıkça sahtedir.

## Yükleme anahtarı

Yayın derlemesi (`bundleRelease`, `assembleRelease`) yalnız yükleme anahtarıyla çalışır; anahtar yoksa durur (`app/android/app/build.gradle.kts`). `STOCKGAME_KEY_PROPERTIES` ortam değişkeni, depo dışındaki bir dosyanın tam yoludur. Dosyanın adı `upload.properties` olsun; bu ad ve `.jks` git'e girmez:

```properties
storeFile=C:/anahtarlar/upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

- Yolda `\` yerine `/` yazılır. Paroladaki her `\` iki kez yazılır. Göreli `storeFile`, bu dosyanın klasörüne göredir.
- Bu dosya ya da anahtar deponun içindeyse (ana klasör ya da herhangi bir worktree) derleme durur. Debug derlemesi anahtar istemez.
- Yalnız ölçüm için `-PdebugSigning=true` debug anahtarıyla imzalar ([`test-stratejisi.md`](test-stratejisi.md) > Ölçüm derlemesi). O paket yüklenmez; denetim onu reddeder.

Her yüklemeden önce, depo kökünden:

```
engine/.venv/Scripts/python scripts/check_release.py app/build/app/outputs/bundle/release/app-release.aab
```

- Denetlenenler: imza (tek anahtar, süresi geçerli, Android Debug değil, paket sonradan değişmemiş), modül (yalnız `base`), izinler (yalnız beklenenler, reklam kimliği yok), `debuggable`, hedef API 36 ve en eski 24, `pubspec.yaml` sürümü, 64 bit `.so` dosyalarının ve APK içindeki yerlerinin (`BundleConfig.pb`) 16 KB hizası, gizli bilgi izleri.
- Çıkış kodları: 0 yüklenebilir; 1 yükleme, nedenler listelenir; 2 denetim yapılamadı.
- Çıkış 0'da yazılan SHA-256, Play Console'daki yükleme sertifikasınınkiyle aynı olmalıdır.
- Gizli bilgi araması bir güvenlik ağıdır; `sb_secret_`, `service_role`, `MARKET_SEED` ve `PRIVATE KEY` yazılarını arar. Düz metinde, base64 içinde (eski Supabase anahtarı bir JWT'dir), UTF-16 metinde ve gzip dosyasında (`NOTICES.Z`) bulur.
  - Göremedikleri: bu yazıları taşımayan bir değer (ör. tohumun kendisi), parçalara bölünmüş ya da şifrelenmiş metin, gzip dışında bir sıkıştırma (ör. zip, PNG içi).
  - `libflutter.so` içindeki `PRIVATE KEY` sayılmaz: TLS kodunun etiketidir.

## Depo sertleştirme

`main` dal koruması (PR zorunlu, `engine` ve `app` yeşil, zorla push/silme kapalı, onay 0; yönetici muaf olduğu için tek geliştirici kilitlenmez), Dependabot sürüm ve güvenlik güncellemeleri, bağımlılık uyarıları, CodeQL varsayılan kurulumu açık (diller ilk taramadan sonra doğrulanır).
