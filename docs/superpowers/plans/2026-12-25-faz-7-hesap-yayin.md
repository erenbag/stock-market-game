# Faz 7: Hesap ve yayın — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Durum: Onaylandı (2026-12-25), ilk yayının hesapsız çıkması dahil (Karar 1).** Bölüm A, Faz 6 dalının üstünde yürür; PR'ı Faz 5 (PR #80) ve Faz 6 (PR #89) birleştikten sonra birleşir. Karar 2 ve 3 Bölüm B'den, 5 ve 6 Bölüm C'den önce ayrıca sorulur.

**Goal:** Oyun mağazaya çıkar. Yeni oyuncu 2 dakikada ilk alımını yapar, dönen oyuncu yokken ne olduğunu görür. İsteyen, ikinci adımda hesap açıp ilerlemesini yeni telefona taşır.

**Architecture:**
- Faz üç bölümdür. **A** kullanıcıdan hiçbir şey istemez. **B** kapalı test ve mağazadır, kullanıcının hesabı ve kararları gerekir. **C** hesap ve eşitlemedir, B'yi bekletmez (Karar 1).
- Tek gerçek kaynak telefondaki defterdir (ADR-0007). Bulut yalnız bir kopya tutar; sunucuda para hesabı yoktur.
- Misafirin sunucuda kimliği yoktur. Hesap ilk kez "Google ile giriş" ile doğar ve o an defterin kopyası yüklenir. ADR-0008'deki anonim giriş ve bağlama adımı kalkar (ADR-0013).
- "Sen yokken" özeti ayrı kayıt tutmaz; defterden okunur. Yalnız ayrılma anı ve o anki toplam değer `settings`'e yazılır.
- Fiyat motoru ve `schema_version` 1 değişmez. Defter şeması v2 kalır, göç yoktur.

**Tech Stack:** Flutter 3.50.3, drift 2.36 (mevcut). A ve B'de yeni paket yok. C'de `supabase_flutter` 2.18.x, `google_sign_in`; yerelde Supabase CLI + Docker.

**Spec:** `docs/tasarim.md` (esas); `docs/plan.md` > Faz 7; `docs/gereksinimler.md` FR-13…15, NFR-07, 08, 12; `docs/veri-modeli.md` §6-8, §10; `docs/guvenlik.md`; ADR-0007, 0008, 0010.

## Kapsam sorusu: ilk kapalı test için hesap gerekli mi?

**Hayır.** Google Play hesap istemez. Kapalı testin şartı 12 testçi ve 14 gündür; oyunun kendisi misafirle eksiksiz çalışır.

| | Misafirle başla, hesap sonra (**öneri**) | Hesapla başla |
| --- | --- | --- |
| Kişisel veri | Uygulama hiçbir şey toplamaz. Veri güvenliği formu "veri toplanmıyor" olur | E-posta, kullanıcı kimliği ve ilerleme yurt dışında durur; 13-17 yaş dahil |
| Hukuk | Kısa gizlilik politikası yeter | KVKK aydınlatması ve yurt dışına aktarım dayanağı gerekir (aşağıda) |
| Para | 25 dolar (Play) | 25 dolar; ücretsiz Supabase durabilir, durmayan plan ayda 25 dolar |
| İş | Bölüm A + B | Test başlamadan bir de Bölüm C |
| Oyuncunun kaybı | Telefon değişince ya da uygulama silinince ilerleme gider; bir kez açıkça söylenir | Kaybolmaz |
| Risk | Hesap akışı 12 kişilik ilk testte denenmez | Giriş ya da eşitleme hatası bütün testi durdurabilir |

**Öneri:** kapalı test **ve ilk mağaza sürümü** misafirle çıkar. Hesap sonraki sürümdür. Bölüm C'nin yerel kısmı 14 günlük beklemede yazılabilir.

## Dış kurallar (2026-12-25'te bakıldı)

| Konu | Bugünkü kural | Plana etkisi | Kaynak |
| --- | --- | --- | --- |
| Play kaydı | Bir kez 25 dolar, 18 yaş, kimlik doğrulama; kişisel hesapta gerçek Android telefonla doğrulama. Ön ödemeli kart geçmez | Görev 13 | [6112435](https://support.google.com/googleplay/android-developer/answer/6112435) |
| Kişisel hesapta görünen bilgi | **Yasal ad, ülke ve geliştirici e-postası mağazada görünür**; para kazanan uygulamada açık adres de | Karar 3 | [13628312](https://support.google.com/googleplay/android-developer/answer/13628312) |
| Hesap türü | "Hisse alım satımı" gibi finans hizmeti veren uygulama kuruluş hesabı ister. Sayfa oyun ve simülasyondan söz etmez | Risk P1 | [13634885](https://support.google.com/googleplay/android-developer/answer/13634885) |
| Kapalı test | 13.11.2023'ten sonraki kişisel hesapta: başvuru anında en az 12 testçi, son 14 gün kesintisiz kayıtlı. Ayrılan testçinin günü baştan sayılır. İnceleme genellikle 7 gün | Görev 14, 15 | [14151465](https://support.google.com/googleplay/android-developer/answer/14151465) |
| Hedef API | Yeni uygulama ve güncelleme API 36 | Flutter 3.50.3 zaten 36 (`FlutterExtension.kt`) | [11926878](https://support.google.com/googleplay/android-developer/answer/11926878) |
| 16 KB bellek sayfası | Uymayan güncelleme 1 Şubat 2027'den sonra yayımlanamaz | Görev 6 `libsqlite3.so` ve diğerlerini denetler | [page-sizes](https://developer.android.com/guide/practices/page-sizes) |
| Veri güvenliği formu | Kapalı testte de zorunlu; veri toplamayan da doldurur. Yalnız iç test muaf | Görev 8, 13 | [10787469](https://support.google.com/googleplay/android-developer/answer/10787469) |
| Gizlilik politikası | Veri toplanmasa da mağazada ve uygulama içinde bağlantı; herkese açık web sayfası, PDF değil | Görev 7 | [9859455](https://support.google.com/googleplay/android-developer/answer/9859455) |
| Finans bildirimi | Kapalı testte de zorunlu; "finansal özellik yok" seçeneği var. Simülasyon için ayrı madde yok | Görev 8 | [13849271](https://support.google.com/googleplay/android-developer/answer/13849271) |
| Kumar | Yasak, gerçek değerde ödül içindir. Oyunda gerçek para, ödül ve şans öğesi yok | IARC anketi dürüst doldurulur | [9877032](https://support.google.com/googleplay/android-developer/answer/9877032) |
| Yaş | Hedef yaş grubu 13 altını içerirse Aile politikası gelir | Yalnız 13-15, 16-17, 18+ seçilir | [9867159](https://support.google.com/googleplay/android-developer/answer/9867159) |
| Hesap silme | Hesap açılan uygulamada: uygulama içinden **ve** web bağlantısıyla silme. Dondurmak silme sayılmaz | Yalnız C | [13327111](https://support.google.com/googleplay/android-developer/answer/13327111) |
| **Türkiye, 5651 değişikliği (7578)** | 1 Kasım 2026'dan beri oyun platformu derecelendirilmemiş oyunu ancak en yüksek yaş sınıfıyla sunabilir. Yük platformdadır, geliştiriciye ayrı görev yazılmamış. Alt düzenlemenin çıkıp çıkmadığı doğrulanamadı | IARC anketi testten önce biter; mağazadan önce yeniden bakılır | [CMS](https://cms.law/en/tur/legal-updates/tuerkiye-s-amends-internet-law-with-new-framework-for-digital-game-platforms-and-enhanced-obligations-for-social-network-providers) (hukuk bürosu özeti; resmî metin RG 33240) |
| Supabase ücretsiz | 2 proje, 50.000 aylık kullanıcı, 500 MB, 5 GB çıkış, yedek yok. 7 gün az etkinlikte durur, 1 yıl içinde açılır. Pro ayda 25 dolar | Görev 19 | [pricing](https://supabase.com/pricing), [pausing](https://supabase.com/docs/guides/platform/free-project-pausing) |
| Supabase anahtarları | `anon` ve `service_role` 2027 başında kaldırılıyor; yerine `sb_publishable_…` ve `sb_secret_…` | Uygulamaya yalnız `sb_publishable_…` girer; belgelerdeki "anon anahtarı" buna döner | [api-keys](https://supabase.com/docs/guides/api/api-keys) |
| Supabase e-postası | Hazır gönderici **yalnız proje ekibine**, saatte 2 ileti; gerçek kullanıcı için kendi SMTP hizmeti gerekir | E-postayla giriş ilk hesap sürümünde yok (Karar 5) | [auth-smtp](https://supabase.com/docs/guides/auth/auth-smtp) |
| Anonim giriş | IP başına saatte 30; anonim kullanıcılar kendiliğinden silinmez | Kullanılmaz | [auth-anonymous](https://supabase.com/docs/guides/auth/auth-anonymous) |
| Google ile yerel giriş | `google_sign_in` + `signInWithIdToken`; Android ve Web istemci kimliği; imza sertifikasının SHA-1'i | Görev 16 | [auth-google](https://supabase.com/docs/guides/auth/social-login/auth-google?platform=flutter) |
| KVKK | Aydınlatma her durumda gerekir (m. 10). Yurt dışına **sürekli** aktarım tek başına açık rızayla olmaz: yeterlilik kararı ya da uygun güvence gerekir; standart sözleşme 5 iş gününde Kuruma bildirilir. Sicil kaydından muafiyet (50 çalışan ve 100 milyon TL altı) kanundan muafiyet değildir | C'nin ön şartı | [aktarım rehberi](https://www.kvkk.gov.tr/Icerik/8142/Kisisel-Verilerin-Yurt-Disina-Aktarilmasi-Rehberi), [aydınlatma](https://www.kvkk.gov.tr/Icerik/2033/Aydinlatma-Yukumlulugu-), [sicil](https://www.kvkk.gov.tr/Icerik/7646/Kamuoyu-Duyurusu-Veri-Sorumlulari-Siciline-Kayit-Yukumlulugune-Iliskin-Istisna-Kriterinde-Degisiklik-Yapilmasi-Hakkinda-) (sayfalar açılamadı, arama özetinden okundu) |

KVKK ve 5651 satırları hukuki görüş değildir. C canlıya çıkmadan önce bir uzmana sorulur.

## Global Constraints

- Gerçek para, gerçek şirket, yatırım tavsiyesi, şans öğesi ve reklam yok. Reklam kimliği istenmez: birleşik manifestte `AD_ID` izni bulunmaz.
- Kişisel veri en az: A ve B'de sıfır. C'de yalnız e-posta, kullanıcı kimliği ve defter kopyası; ad, fotoğraf, doğum tarihi, takma ad yok.
- `sb_secret_…`, `service_role`, yükleme anahtarı ve parolalar depoya, uygulamaya, günlüğe ve ajana girmez.
- "Şimdi" sunucu saatidir; özetteki süreler imleçten (`market_cursor`) hesaplanır, cihaz saatinden değil.
- Para `int` kuruş, yuvarlama yarım yukarı. İki defterin parası **hiçbir zaman** toplanmaz.
- Defter silinmez; bozuk, eski ya da seçilmeyen kopya klasöre taşınır.
- Ekran metni ARB'de (`tr` + `en`). Ajan kullanıcı adına hesap açmaz, form göndermez, şart kabul etmez.
- Testler elle yazılmış değerlerle karşılaştırır; her görev RED çıktısıyla başlar. Commit mesajları İngilizcedir.

## Review Focus

1. **Oyuncu haftalarca yoktur, hissesi satılmıştır.** Özet doğru tutarı bir kez söyler; uygulama özet görülmeden kapanırsa yeniden söyler. → Görev 3, 4.
2. **Açılışta her şey üst üste gelir:** tur, misafir uyarısı, özet, yeni seviye, ders pop-up'ı. Sıra bellidir, pencere pencerenin üstüne çıkmaz. → Görev 4, 5.
3. **Defter bozuktur ya da piyasa sıfırlanmıştır.** Eski dosya kaybolmaz, yarım taşıma yeni defteri bozmaz. → Görev 1, 2.
4. **İki telefonda oynanmıştır.** Para çoğalmaz, unvan geri gitmez, seçilmeyen kopya saklanır. → Görev 10, 17.
5. **Yayımlanan paket yanlış imzalı ya da gizli bilgili olabilir.** Yüklemeden önce betik denetler. → Görev 6.

---

## Bugünkü durum (koddan okundu)

- `AccountController.appliedEvents` yalnız bellektedir. Özet görülmeden uygulama ölürse olay unutulur; bu yüzden özet defterden okunmalıdır. Gereken her şey defterdedir: `trades.source = 'stop_loss'`, `dividend_payouts`, `stop_orders`/`fund_orders` `status` ve `closed_ms`, `level_events`.
- Portföyün geçmiş değeri defterde yoktur. Ayrılırken yazılmazsa "yokken ne kadar değişti" ancak kabaca bulunur.
- `LevelUpWindow` açık pencereyi bekler (`_top is PageRoute`), `LessonOffers` da öyle. Özet normal pencere olursa ikisi de onu kendiliğinden bekler; tek eksik özetin **önce** gelmesidir.
- Bozuk dosya (`SQLITE_CORRUPT` 11, `SQLITE_NOTADB` 26) bugün `TradeBlock.storage` olur ve "yer aç" der (#83).
- `candles/1d` hiç kırpılmaz (`PublicData.trim`). İlk günlük mumlar bir piyasanın değişmez izidir; piyasa kimliği için motora alan eklemek gerekmez (#81).
- `release` derlemesi debug anahtarıyla imzalanır (#71). Uygulama simgesi Flutter'ın varsayılanıdır. `small_office` ve `big_office` görselleri yoktur.
- `verify` yayın klasöründe fazladan dosya kabul etmez, ama `fetch` yalnız manifestteki dosyaları indirir. Gizlilik sayfası `verify`'dan **sonra** klasöre konursa aynı GitHub Pages adresinde durabilir.
- Docker Desktop kurulu ama kapalıdır; Supabase CLI kurulu değildir (`npx` ile çalışır).

## Zaman ve para kuralları

| Konu | Kural |
| --- | --- |
| Hangi saat? | Süre = yeni imleç − ayrılırkenki imleç. İmleç yayımlanmış son tick'i geçemez ve geri gitmez; cihaz saatini değiştirmek en çok 18 saat kazandırır |
| Özet ne zaman hazır? | Açılış ya da dönüşten sonraki yenileme sunucuya ulaşınca (`clockChecked`), yakalama ve seviye değerlendirmesi bitince. İnternet yoksa, yayımlanmış veri bitmişse ya da fiyat eksikse özet bekler, oyun ve seviye penceresi beklemez. Geç gelen özet yalnız dönüş anına kadar olanı anlatır; sonrasını bildirimler anlatır |
| Ayrılma anı | Uygulama arka plana geçerken imleç ve toplam değer yazılır. Gösterilecek özet varken yazılmaz, yoksa görülmeden silinirdi. Uygulama çökerse eski an kalır: özet biraz fazla söyler, eksik söylemez |
| Değer değişimi | Şimdiki toplam − ayrılırkenki toplam. Dışarıdan para girmediği için fark kazanç ya da kayıptır. Biri bilinmiyorsa satır çıkmaz |
| Piyasa sıfırlanırsa | Eski defter klasöre taşınır, 100.000 TL ile yeni defter açılır. Unvan, ders ve pop-up kayıtları taşınır (unvan geri alınmaz); para, hisse ve emir taşınmaz |
| Bulut ve telefon farklıysa | **Tek kopyanın parası bütünüyle** seçilir, oyuncuya sorulur (Karar 6). Unvan ve derslerde birleşim alınır; zamanlar seçilen kopyanın imleciyle sınırlanır |
| Çevrimdışı işlem | Her zamanki gibi deftere yazılır, "yüklenecek" işareti kalır. Kopya bağlantı gelince bir kez yüklenir; ara hâller yüklenmez |
| Eski kopya geri yüklenirse | Yakalama o kopyanın imlecinden bugüne kadar çalışır: zarar kes, temettü ve fon emri bir kez uygulanır |
| Saat ileri alınıp çevrimdışı oynamak (#84) | Tek oyunculu oyunda kabul; ligden önce çözülür (#21'e not) |

**Özet ne söyler?** (`AwayPresentation`)

| Yokluk | Para olayı var | Para olayı yok |
| --- | --- | --- |
| 1 saatten az | Altta kısa bildirim (`notice`), pencere yok | Hiçbir şey |
| 1-8 saat | Pencere | Hiçbir şey |
| 8 saat - 7 gün | Pencere: değer değişimi, olaylar, en çok 3 haber | Aynı pencere, "Emirlerinde ve temettüde hareket olmadı" |
| 7 günden çok | Aynı; süre günle yazılır, "7 günden eski haberlerin çoğu listede yok" eklenir | Aynı |

- **Para olayı:** zarar kes satışı, kapanan zarar kes, gerçekleşen ya da gerçekleşmeyen fon emri, 0'dan büyük temettü. En yeni 5 satır; fazlası "ve {n} hareket daha" olur ve Portföy'e götürür.
- **Satırlar:** "Zarar kes çalıştı: 10 adet C1, ₺39,50 fiyattan satıldı. Hesabına ₺394,60 geçti." · "C1 10 adet için ₺8,50 temettü ödedi." · "Fon emrin gerçekleşti: 97,560975 pay DNGE." · "Fon emrin gerçekleşmedi, ayrılan para serbest." · "Zarar kes emrin kapandı: elinde bu hisse kalmamıştı."
- Yokluk 2 günü geçtiyse ve satış varsa: "Eski satışların fiyatı yaklaşıktır."
- **Haber:** yalnız eldeki ya da yokken satılan şirketlerin, `newsFeed`'de duran en yeni 3 haberi; yokluk sırasında çıkmış şirket haberleridir, sektör haberi girmez. İyi/kötü etiketi, "al/sat" sözü yoktur.
- **Seviye:** `progress.level > levelShown` ise tek satır: "Yeni unvan: Yatırımcı". Ayrıntıyı ardından gelen seviye penceresi anlatır.
- **Sıra:** piyasa sıfırlama penceresi ya da tur → misafir uyarısı → özet → seviye penceresi → ders pop-up'ı. Açık bir işlem penceresi varsa hepsi onun kapanmasını bekler.
- **Uygulama açıkken** çalışan zarar kes ve kapanan fon emri aynı cümleyle alttaki bildirimde görünür (#45 notu).

## Dosya yapısı

```
app/lib/domain/away_summary.dart                 # AwaySummary, buildAwaySummary
app/lib/domain/market_marker.dart                # which market a ledger belongs to
app/lib/data/ledger/ledger_archive.dart          # moves a ledger into its own folder
app/lib/ui/away/{away_window,away_texts,account_notices}.dart
app/lib/ui/tour/{first_tour,guest_warning}.dart
app/lib/ui/ledger/{damaged_note,market_reset_dialog}.dart
app/android/app/build.gradle.kts                 # upload key from a file outside the repo
scripts/check_release.py                         # inspects the .aab before an upload
web/gizlilik.html                                # copied to Pages after `verify`
docs/yayin.md                                    # store texts, forms, checklists, rollout, rollback
docs/adr/0013-guest-without-server-identity.md
--- part C ---
supabase/{config.toml,migrations/*.sql,tests/*.sql}
app/lib/data/cloud/{cloud_copy,cloud_store,ledger_merge}.dart
app/lib/cloud_controller.dart
app/lib/ui/profile/{account_section,conflict_dialog,delete_account_screen}.dart
web/hesap-sil.html
```

---

## Görevler

| Bölüm | Dalga | Görevler | Paralellik |
| --- | --- | --- | --- |
| **A: kullanıcı gerekmez** | A1 | 0 | Herkes üstüne kurar |
| | A2 | 1 → 2; 3; 6; 7; 8; 9 | Ayrı dosyalar; 2, 1'in arşivini kullanır |
| | A3 | 4 → 5 | Sırayla: ikisi de ARB, `main.dart` ve `app_shell.dart`'a dokunur; 1 ve 2'nin ekranları bundan önce biter |
| | A4 | 11 | A'nın kapanışı |
| **B: yayın** | B | 12 → 13 → 14 → 15 | Kullanıcı adımları araya girer |
| **C: hesap** | C1 | 10 (9'dan sonra) | Yerelde; B'nin 14 günlük beklemesinde |
| | C2 | 16 → 17 → 18; 19 | Kullanıcının Supabase ve Google hesabı gerekir |
| **Kapanış** | | 20 | |

Dallar: `phase-7a-release-prep`, `phase-7b-release`, `phase-7c-account`; her biri ayrı PR. Görev 9 ve 10 yalnız Karar 1 ve 5 "C yapılacak" derse başlar.

## Bölüm A: kullanıcıdan bir şey gerekmez

### Task 0: ADR ve belgeler

**Files:** Create `docs/adr/0013-guest-without-server-identity.md`; Modify `docs/{gereksinimler,veri-modeli,guvenlik,plan,tasarim-ekranlar}.md`, ADR-0008 (durum satırı).

- [ ] ADR-0013: misafir sunucuda kayıtlı değildir; kopya bir SQLite dosyasıdır; ADR-0008'in anonim giriş ve `linkIdentityWithIdToken` kısmının yerine geçer, Supabase kararı kalır.
- [ ] FR-13: "anonim kimlik" → "kimlik yok". FR-14: "aynı kimlik bağlanır" → "defter hesaba yüklenir, yeni telefonda geri gelir". FR-15: yukarıdaki özet tablosu ve Görev 5'in tur adımları; açık soru 7 kapanır. NFR-12: `minSdk` 24 (Android 7.0) karar olur.
- [ ] `veri-modeli.md`: yeni `settings` anahtarları (Görev 2, 3, 5); §10 Görev 9-10'a göre yeniden yazılır. `guvenlik.md` > Yedekleme: Android yedeği kapalı kalır, çünkü WAL kopyası yarım olabilir ve veri telefondan yalnız oyuncunun açtığı hesapla çıkar.
- [ ] Ekranlar 34-41 (özet, bildirim, tur, misafir uyarısı, bozuk defter, piyasa sıfırlama, profil, gizlilik) HTML'de çizilir; bitti ölçütü: kullanıcı planla ya da ayrıca onaylar. Doğrula: belgelerdeki bağlantılar açılır, `rg "anonim" docs` yalnız eski kararları bulur. Commit: `docs: guest without a server identity and phase 7 requirements`.

### Task 1: Bozuk defter için ayrı mesaj ve yeniden başlama (#83)

**Files:** Create `data/ledger/ledger_archive.dart`, `ui/ledger/damaged_note.dart`; Modify `ledger_database.dart`, `account_controller.dart`, `trade_texts.dart`, `sheet_widgets.dart`, `portfolio_tab.dart`, `profile_screen.dart`, ARB; Test `test/data/ledger/ledger_archive_test.dart`, `test/ui/{account_controller,damaged_ledger}_test.dart`.

**Interfaces — Produces:**
```dart
enum ArchiveReason { damaged, market, replaced }
/// Moves the closed ledger with its -wal and -shm files to `ledger-<reason>-<n>` next to it.
Future<Directory> archiveLedger(File ledger, ArchiveReason reason);
bool isLedgerDamaged(Object error);      // SQLITE_CORRUPT, SQLITE_NOTADB, LedgerVersionMismatch
// TradeBlock.ledgerDamaged; AccountController: Future<bool> startOver();   // only when damaged
```

- `-wal` ve `-shm` önce, asıl dosya en son taşınır. Arada ölürse asıl dosya yerindedir ve düğme yeniden çıkar; yeni defterin yanında eski `-wal` hiç kalmaz.
- Metin: "Hesap kaydın bozulmuş, açılamıyor. Telefonunda yer açmak bunu düzeltmez." Düğme "Yeniden başla" ikinci kez sorar: "100.000 TL ile baştan başlarsın. Eski kayıt telefonunda saklanır, ama oyunda açılmaz."

- [ ] Başarısız testler:
  - İlk 100 baytı bozulmuş dosya → `ledgerDamaged`, metinde "yer aç" geçmez; disk dolu (13) → yine `storage`; kısıt hatası (19) ve `LedgerTooNew` → "Yeniden başla" yok.
  - `startOver()` → nakit `10000000`, seviye 1, `ledger-damaged-1/ledger.sqlite` eski dosyayla bayt bayt aynı; ikinci kez `ledger-damaged-2`.
  - `-wal` taşındıktan sonra hata → `false`, asıl dosya yerinde; sonraki deneme tamamlar.
  - Sağlam defterde `startOver()` hiçbir dosyaya dokunmaz ve `false` döner. Yanda duran `ledger.sqlite.backup-v1`, `.lost-v1` olur.
- [ ] Uygula. Commit: `feat(app): own message and a fresh start for a damaged ledger (Closes #83)`.

### Task 2: Piyasa sıfırlamasını tanı (#81)

**Files:** Create `domain/market_marker.dart`, `ui/ledger/market_reset_dialog.dart`; Modify `account_controller.dart`, `progress_store.dart`, `ledger_rows.dart`, `trade_texts.dart`, ARB, `docs/runbook.md` 13.1; Test `test/domain/market_marker_test.dart`, `test/ui/market_reset_test.dart`, `engine/tests/test_publish.py`.

**Interfaces — Produces:**
```dart
/// First daily candle of the three alphabetically smallest company ids: "AKMH:1766005200000:4000:4100:3950:4050|…".
String? marketMarker(MarketSnapshot s);                   // null when a candle is missing
enum MarketMatch { same, other, unknown }
MarketMatch matchMarket(String stored, MarketSnapshot s);
// settings key `market_marker`; TradeBlock.marketReset; AccountController: Future<bool> startInNewMarket();
```

- İz yayımlanmış mumdan kurulur, tohum hakkında bir şey söylemez. Üç şirket, kimliği alfabe sırasında en küçük olan üçüdür; dosyadaki sıra önemsizdir. Yukarıdaki örnek yalnız biçimi gösterir. İzi olmayan eski defter bugünkü piyasayı benimser.
- Denetim yakalamadan **önce** çalışır: başka piyasanın verisi eski deftere hiç uygulanmaz. `unknown` hiçbir şeyi kapatmaz.
- Pencere: "Piyasa yeniden başladı. Yeni piyasada 100.000 TL ile başlıyorsun. Unvanın ve derslerin duruyor."

- [ ] Başarısız testler:
  - Aynı mumlar → `same`; üç şirketten birinin kapanışı 4050 yerine 4051 → `other`; şirketlerden biri dosyada yok → `unknown`. Yeni günler ve başka bir şirketin eklenmesi eşleşmeyi bozmaz (denetim yalnız izde yazılı üç şirkete bakar).
  - 10 × 42,10'luk C1'i olan defter + başka piyasa → `marketReset`; onaydan önce `trades` 1 satır ve imleç aynı.
  - Onay → nakit `10000000`, hisse ve emir yok; seviye 2 ve 6 ders duruyor, `attained_ms` ve `completed_ms` yeni imlece eşit; `runAudit` boş; eski dosya `ledger-market-1/` içinde.
  - Motor: `test_first_daily_candle_is_never_trimmed` (`trim`, son mumdan 500 gün sonrası için çağrılır, ilk günlük mum yerindedir).
- [ ] Uygula. Runbook 13.1'e: `genesis --force` oyuncuların parasını sıfırlar, bu yüzden son çaredir. Commit: `feat(app): notice a market reset and keep titles and lessons (Closes #81)`.

### Task 3: Yokluk özeti, alan ve defter (#45)

**Files:** Create `domain/away_summary.dart`; Modify `ledger_rows.dart`, `progress_store.dart`, `account_controller.dart`; Test `test/domain/away_summary_test.dart`, `test/data/ledger/away_test.dart`, `test/ui/account_controller_test.dart`.

**Interfaces — Produces:**
```dart
enum AwayPresentation { none, notice, window }
class AwaySummary { int sinceMs; int untilMs; int? beforeKurus; int? afterKurus;
  List<AppliedEvent> events; int hiddenEvents; List<FeedItem> news; int? newLevel;
  AwayPresentation presentation; }
AwaySummary buildAwaySummary({required int sinceMs, required int untilMs, int? beforeKurus,
    int? afterKurus, required List<AppliedEvent> events, required List<FeedItem> feed,
    required Set<String> companyIds, int? newLevel});
// LedgerRows: Future<List<AppliedEvent>> readEvents({required int afterMs, required int untilMs});
// ProgressStore: Future<void> markAway(int sinceMs, int? totalKurus);
// ProgressState: int? awaySinceMs, int? awayTotalKurus
// AccountController: AwaySummary? get awaySummary; bool get awayPending; Future<bool> markAwayShown();
```

- `settings`: `away_since_ms`, `away_total_kurus`; ikisi tek işlemde yazılır. Buluta gitmez.
- `awayPending` yalnız yenileme ve değerlendirme sürerken doğrudur; internetsiz açılışta yenileme bitince yanlışa döner.
- İlk kez güncelleyen oyuncuda ayrılma anı yoktur: özet çıkmaz, ilk arka plana geçişte yazılır.

- [ ] Başarısız testler (`noon` = 1798804800000; C1 42,10; 10 adet alınmış, nakit 9.957.858):
  - Ayrılırken toplam `9999958`. Yokken fiyat 39,50, zarar kes 40,00 → satış net `39460`, nakit `9997318`, fark `-2640`, değişim `-3` bp.
  - 59 dk 50 sn + satış → `notice`; 60 dk + satış → `window`; 7 sa 59 dk 50 sn olaysız → `none`; 8 sa olaysız → `window`.
  - Olay tam `sinceMs`'te → yok; tam `untilMs`'te → var. Elle iptal edilen emir ve 0 kuruşluk temettü yok. 10 × 0,85 temettü → `850`.
  - 7 olay → 5 satır, `hiddenEvents` 2. 5 haberden en yeni 3'ü; elde olmayan şirketin haberi yok; yokken tamamı satılan şirketinki var.
  - Fiyatı bilinmeyen hisse → `afterKurus` `null`, olaylar yine listelenir.
  - Olay uygulandıktan sonra, `markAwayShown`'dan önce uygulama yeniden başlar → aynı özet; sonra başlar → özet yok.
  - Özet beklerken yeniden arka plana geçiş `away_since_ms`'i değiştirmez.
  - Cihaz saati 30 gün ileri, veri 12 saat ileri, sunucuya ulaşıldı → süre gerçek süredir; ulaşılamadı → `awaySummary` `null`, `awayPending` `false`.
- [ ] Uygula; her test sonunda `runAudit` boş. Commit: `feat(app): work out what happened while the player was away`.

### Task 4: Özet penceresi ve uygulama içi bildirim (#45)

**Files:** Create `ui/away/{away_window,away_texts,account_notices}.dart`; Modify `main.dart`, `app_shell.dart`, `level_up_dialog.dart`, ARB; Test `test/ui/{away,account_notices}_test.dart`, `test/ui/level_test.dart`.

**Interfaces — Produces:** `class AwayWindow extends NavigatorObserver` (`LevelUpWindow` ile aynı kalıp); `class AccountNotices extends StatefulWidget`; `String awayEventText(AppLocalizations l10n, Universe u, AppliedEvent e, String locale)`.

- `LevelUpWindow` ve `AppShell`'in `dividendPaid` teklifi, `awayPending` doğruyken ya da gösterilmemiş özet varken bekler.
- Düğmeler "Portföyü aç" ve "Tamam". Pencere dışına dokunmak kapatmaz. Bildirim 6 saniye durur, ekran okuyucuya duyurulur; işlem penceresi açıkken bekler. Zaten özette olan olay bildirimde yinelenmez. Bekleyen olay 3'ten çoksa tek bildirim çıkar: "Hesabında 7 hareket oldu", düğmesi "Portföyü aç".

- [ ] Başarısız testler:
  - 2 saat yokluk + satış → pencerede `Zarar kes çalıştı: 10 adet Bulutkuşu Yazılım, ₺39,50 fiyattan satıldı.`, `₺394,60` ve `▼ %0,03`; "Tamam" ve yeniden başlatma → pencere yok.
  - Aynı anda özet, seviye 2 ve ilk temettü → sıra özet, seviye penceresi, `temettu` pop-up'ı; hiçbir anda iki pencere yok.
  - İşlem penceresi açıkken dönüş → özet pencere kapanınca gelir. İnternetsiz açılış → özet yok, seviye penceresi var; bağlantı gelince özet.
  - Uygulama açıkken satış → bildirim bir kez; gerçekleşmeyen fon emri → `Fon emrin gerçekleşmedi, ayrılan para serbest.`
  - 31 gün → `31 gündür yoktun` ve eski haber açıklaması. %200 yazıda taşma yok.
- [ ] Uygula. Commit: `feat(app): welcome-back summary and in-app notices`.

### Task 5: İki dakikalık tur ve misafir uyarısı (#45, #43'ün uyarı kısmı)

**Files:** Create `ui/tour/{first_tour,guest_warning}.dart`; Modify `main.dart`, `app_shell.dart`, `office_screen.dart`, `monitor_screen.dart`, `stock_screen.dart`, `trade_sheet.dart`, `lesson_popup.dart`, `profile_screen.dart`, ARB; Test `test/ui/{tour,guest_warning}_test.dart`.

**Interfaces — Produces:** `enum TourStep { office, market, stock, buy, done }`; `class FirstTour extends ChangeNotifier { TourStep? step; void skip(); }`. `settings`: `tour_done`, `guest_warned`. `AccountController`: `Future<bool> markTourDone()`, `markGuestWarned()`.

- **Adımlar:** monitöre dokun → bir hisse seç → AL → adet gir ve onayla → "İlk hisseni aldın. Değeri Portföy'de." Her adım ekranın üstünde bir cümledir, gerçek ekranı kullanır. "Turu geç" hep görünür.
- **Para gerçektir:** alım deftere yazılır, komisyon kesilir. Hazır adet 1'dir. Hisseyi oyuncu seçer: "İstediğin hisseyi seç. Bu bir öneri değildir."
- Tur, hiç işlemi olmayan yeni defterde ve hesap hazırken başlar. İnternet yoksa bekler. Uygulama kapanırsa baştan başlar; alım yapıldıysa bitmiş sayılır.
- Turda pop-up çıkmaz ve görüldü yazılmaz: `al-sat` sonraki hisse açılışında gelir.
- **Misafir uyarısı:** ilk işlemden sonra (tur geçildiyse de) bir kez: "İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya da telefon değiştirirsen kaybolur." İşlemi olan eski defterde de bir kez çıkar. Özetten önce gelir: piyasa sıfırlama penceresi ya da tur → misafir uyarısı → özet → seviye penceresi → ders pop-up'ı. Profil'deki Veri kartında aynı bilgi kalıcı durur. Hesap düğmesi C'ye kadar yoktur.

- [ ] Başarısız testler:
  - Yeni kurulum → ilk adım; C1'den 1 adet → nakit `9995786` (100.000,00 − 42,10 − 0,04), tek işlem, `tour_done`; yeniden başlatınca tur yok.
  - "Turu geç" 1. adımda → tur yok, işlem yok, uyarı yok; sonra elle ilk alım → uyarı bir kez.
  - İşlemi olan Faz 6 defteri → tur yok, uyarı bir kez. Aynı açılışta uyarı, özet ve seviye 2 → sıra uyarı, özet, seviye penceresi; hiçbir anda iki pencere yok. Veri yokken tur başlamaz, veri gelince başlar.
  - Tur sırasında `lesson_popups` boş kalır; sonraki hisse açılışında `al-sat` çıkar.
  - Alım reddedilirse (veri bitti) adım değişmez ve nedeni görünür. %200 yazı ve ekran okuyucu ile tamamlanabilir.
- [ ] Emülatörde ölçülür: turu bilmeyen biri gibi ağır adımlarla ≤ 120 sn. Commit: `feat(app): first tour with a real purchase and a one-time guest notice (Closes #45)`.

### Task 6: Yayın imzası ve paket denetimi (#71)

**Files:** Modify `app/android/app/build.gradle.kts`, `.gitignore`, `docs/guvenlik.md`; Create `scripts/check_release.py`; Test `scripts/tests/test_check_release.py`, `app/test/platform_config_test.dart`.

- Anahtarın yeri `STOCKGAME_KEY_PROPERTIES` ortam değişkenindeki dosyadan okunur; dosya depo dışındadır. Değişken yoksa `bundleRelease` durur. Ölçüm için `-PdebugSigning=true` açıkça yazılır.
- `check_release.py paket.aab`: imza var ve "Android Debug" değil; izinler yalnız beklenenler, `AD_ID` yok; `debuggable` yok; hedef API 36, en eski 24; sürüm `pubspec` ile aynı; bütün 64 bit `.so` dosyaları 16 KB hizalı; paketteki metinlerde `sb_secret_`, `service_role`, `MARKET_SEED`, `PRIVATE KEY` yok. Biri tutmazsa çıkış 1 ve nedeni.

- [ ] Başarısız testler: her koşul için elle kurulmuş küçük bir paket → çıkış 1 ve doğru neden; temiz paket → 0; `.so` hizası `2**12` → 1, `2**14` → 0; değişken yokken `bundleRelease` hata verir, `-PdebugSigning=true` ile derlenir ve `check_release` onu reddeder.
- [ ] Testte üretilen geçici bir anahtarla uçtan uca `.aab` derlenir ve denetimden geçer; anahtar silinir. Commit: `build(app): sign releases with an upload key and inspect the bundle (Closes #71)`.

### Task 7: Gizlilik sayfası ve uygulama içi bağlantı (#46, #55'in metni)

**Files:** Create `web/gizlilik.html`, `scripts/tests/test_web_pages.py`; Modify `publish.yml`, `genesis.yml`, `profile_screen.dart`, ARB; Test `test/ui/profile_test.dart`.

- **Metin (A/B sürümü):** uygulama kişisel veri toplamaz, reklam ve izleme yok; oyun kaydı telefonda durur ve uygulamayla silinir. Piyasa dosyaları GitHub Pages'ten iner, GitHub IP adresini görür. Çökme bilgisi yalnız Google Play'den gelir. Testçilerin e-posta adresi yalnız test için kullanılır, test bitince silinir. İletişim adresi, tarih, 13+. KVKK m. 10 başlıkları (kim, amaç, aktarım, yöntem ve hukuki sebep, haklar) ayrı bölümdür.
- Sayfa `verify` adımından sonra klasöre kopyalanır: `https://erenbag.github.io/stock-market-game/gizlilik.html`. Uygulama metni kendi içinde de gösterir (internetsiz çalışır) ve adresi seçilebilir yazar; bağlantı açma paketi eklenmez.

- [ ] Başarısız testler: zorunlu başlıklar var, dış betik/yazı tipi/çerez yok, yer tutucu kalmışsa `--release` denetimi çıkış 1; iki workflow'da kopyalama `verify`'dan sonra ve yüklemeden önce; sayfa eklenmiş bir siteden `fetch` ve `check` yeşil; Profil'den gizlilik ekranı açılır ve %200 yazıda taşmaz.
- [ ] Birleştikten sonra bir `publish` çalışması ve `curl` ile 200 yanıtı. Commit: `feat: privacy page on the data site and in the app`.

### Task 8: Mağaza dosyası, aşamalı dağıtım ve geri alma (#46, #56)

**Files:** Create `docs/yayin.md`; Modify `docs/runbook.md`, `docs/surec.md`; Test `scripts/tests/test_store_texts.py`.

- **Mağaza metni (tr):** kısa ve uzun açıklama; ilk paragrafta "kurgusal şirketler, oyun parası, gerçek para yok, yatırım tavsiyesi değildir". Tür: Oyun, Simülasyon. "Kazan", "gerçek borsa", "sinyal" sözleri yok.
- **Form yanıtları:** veri güvenliği (toplanmıyor), finans ("finansal özellik yok"), reklam yok, giriş bilgisi gerekmez, hedef yaş 13-15, 16-17, 18+, IARC yanıtları ve her birinin gerekçesi.
- **Dağıtım:** iç test → kapalı test → üretim %10 → %50 → %100, her basamak en az 2 gün. İlerleme şartı: yeni kritik hata yok, çökmesiz oturum ≥ %99, yeni defter hatası yok. İlk üretim sürümünde basamaklı dağıtım Play'de sunulmuyorsa ülke sınırı (yalnız Türkiye) kullanılır; bu, Play Console'da görülünce kesinleşir.
- **Geri alma:** Play eski sürüme döndürmez; dağıtım durdurulur ve düzeltme daha yüksek `versionCode` ile çıkar. Defter şeması geri gidemez (`LedgerTooNew`), bu yüzden şema değiştiren sürüm %10'da en az 7 gün bekler.

- [ ] Başarısız test: kısa açıklama ≤ 80, uzun ≤ 4.000, ad ≤ 30 karakter; yasak sözler ve testte elle yazılmış 20 büyük BIST şirketinin adı yok; ad `config/game.json`'la aynı.
- [ ] Kontrol listesi iç testte bir kez baştan sona uygulanır (Görev 13'ün bitiş ölçütü). Commit: `docs(release): store texts, form answers, staged rollout and rollback (Closes #56)`.

### Task 9: Supabase şeması ve RLS testleri, yerelde (#44)

**Files:** Create `supabase/config.toml`, `supabase/migrations/20270104000000_progress.sql`, `supabase/tests/rls_test.sql`; Modify `ci.yml` (`supabase` işi).

- Tek tablo: `progress_copies(user_id uuid PK → auth.users on delete cascade, version bigint ≥ 1, ledger_schema integer ≥ 1, market_marker text, ledger_gz bytea ≤ 2 MiB, updated_at)`. `profiles` ve takma ad kalkar: hiçbir ekran kullanmaz.
- RLS açık; yalnız `authenticated` rolü ve `auth.uid() = user_id`. Tetikleyici güncellemede `version = eski + 1` ister ve `updated_at`'i sunucu saatiyle yazar.
- `delete_my_account()`: `security definer`, `search_path = ''`, yalnız `auth.uid()` satırını `auth.users`'tan siler; `anon` ve `public` çalıştıramaz. Böylece `service_role` anahtarı hiçbir yerde gerekmez.

- [ ] Başarısız testler (pgTAP, `supabase test db`): A, B'nin satırını okur → 0 satır; günceller → 0 satır; B adına ekler → `42501`; `anon` okur, yazar, silme işlevini çağırır → reddedilir; sürüm 3 → 4 olur, 3 → 5 ve 3 → 3 olmaz; 2.097.153 bayt reddedilir; `delete_my_account()` A'nın iki tablodaki satırlarını 0 yapar, B'ninkiler 1 kalır; RLS'i kapalı `public` tablosu varsa test kırılır.
- [ ] CI işi yerel Supabase'i kurar ve testleri çalıştırır; gerçek proje ve secret kullanmaz. Commit: `feat(cloud): progress table with row level security, tested locally`.

### Task 11: Bölüm A kapanışı

- [ ] Yeni ekranlar `accessibility_test.dart`'ta (360×640, %200 yazı, dokunma alanı, etiket, kontrast); TalkBack listesi güncellenir. API 24 emülatöründe açılış, alım ve imza doğrulaması denenir (NFR-12).
- [ ] Emülatör: Faz 6 sürümünün üstüne kurulum; 10 dk, 3 sa ve (ileri saatle) 31 gün yokluk; özet açıkken zorla durdurma; tur; bozuk defter; uçak modu. Mutasyon denemesi: yokluk sınırları, `markAway` koşulu, arşiv sırası, piyasa denetiminin yeri.
- [ ] `CHANGELOG.md`, `pubspec` `0.5.0+5`, izlenebilirlik (FR-13, FR-15, NFR-08, NFR-12). Tam doğrulama (CLAUDE.md komutları), kod incelemesi, PR.

---

## Bölüm B: kapalı test ve mağaza

**En erken tarihler:** `haber` ve `tuzak-soylenti` derslerini taşıyan sürüm oyuncuya, testçiler dahil, **4 Ocak 2027'den önce verilmez** (runbook 15). Model geçişi (28 Aralık 00.00 UTC) kayarsa bu tarih de kayar. Yalnız geliştiricinin kullandığı iç test önce olabilir.

| En erken | Ne |
| --- | --- |
| Şimdi | Play hesabı, ad, testçi daveti (kimlik doğrulama günler sürebilir) |
| 4 Ocak | Kapalı test açılır |
| 18 Ocak | 12 testçinin 14. günü dolar, üretim başvurusu |
| 25 Ocak civarı | Google yanıtı, %10 dağıtım |

### Task 12: Ad, simge, ofis ve mağaza görselleri (#19)

**Kullanıcı yapar:** adı seçer (Karar 2); simgeyi, iki ofis görselini ve mağaza görsellerini onaylar.

- [ ] Ajan 5 aday ad için Play'de aynı ya da çok benzer ad arar ve bulduğunu yazar; marka tescili sorgusunu kullanıcı yapar. Paket kimliği `io.github.erenbag.stockgame` ilk yüklemeden sonra değişmez.
- [ ] Seçilen ad `config/game.json`'a yazılır, `sync_config.py` çalışır; `sync_config --check` ve `smoke_test` yeşil.
- [ ] Simge (uyarlanabilir Android simgesi + 512 px), tanıtım görseli 1024×500, emülatörden en az 4 ekran görüntüsü 1080×1920 ([ölçüler](https://support.google.com/googleplay/android-developer/answer/9866151)). Marka, gerçek şirket ve kazanç sözü yok.
- [ ] `small_office` ve `big_office` (360×736 dp, 1x/2x/3x, üçü ≤ 150 KB, monitör alanı aynı yerde). Eklenince `OfficePicture`'daki `errorBuilder` ve testi silinir; `office_test.dart` üç dosyanın da pakette olduğunu denetler. Commit: `feat(app): name, icon and office pictures (Closes #19)`.

### Task 13: Telefon ölçümü, Play kurulumu, iç test (#46)

**Kullanıcı kendisi yapar** (ajan parola, kimlik, kart ve anahtar görmez):

1. Mağazada görünecek ayrı bir iletişim e-postası açar.
2. Play Console'da **kişisel** hesap açar, 25 doları öder, kimliğini ve telefonunu doğrular, sözleşmeleri kabul eder.
3. `docs/yayin.md`'deki `keytool` komutuyla yükleme anahtarını depo dışında üretir. Dosyayı ve parolayı iki ayrı yerde yedekler. Play App Signing açılır; uygulama anahtarını Google saklar.
4. Uygulamayı oluşturur, hazır yanıtlarla formları doldurur, IARC anketini gönderir.
5. İmzalı paketi kendi terminalinde derler, `check_release.py`'yi çalıştırır ve iç teste yükler.
6. A36 telefonu USB ile bağlar. Debug imzalı eski sürüm silinmelidir; o telefondaki deneme ilerlemesi gider.

- [ ] Ajan A36'da ölçer: NFR-01 ≤ 500 ms, NFR-02 ortanca ≤ 3.000 ms, paket boyutu, gerçek 00:00'da fon emri, telefonda TalkBack. Aynı anahtarla imzalı Faz 6 sürümünün üstüne kurulum: etkin zarar kes ve bekleyen fon emri kalır. Kayıt `gereksinimler.md`'ye.
- [ ] İç testten kurulan uygulama açılır, fiyat akar, `check_release` çıkışı 0'dır. Bitti: `docs/yayin.md` listesinin iç test bölümü işaretli.

### Task 14: Kapalı test (#46, R9)

**Kullanıcı kendisi yapar:** en az 12, hedef **16** testçi bulur (18 yaş altı için velisiyle konuşur); Google Grubu ya da e-posta listesini kurar; katılım bağlantısını kendi gönderir; 4 Ocak'tan sonra sürümü açar.

- [ ] Ajan hazırlar: testçiye tek sayfalık yönerge (katıl, kur, 14 gün silme ve testten ayrılma, haftada birkaç kez aç), 6 soruluk geri bildirim metni: tur anlaşıldı mı, ders dili, özet doğru mu, para hesabı, çökme, bir daha oynar mıydın. Yanıtlar Play'in özel geri bildirimiyle ya da kullanıcının adresine gelir; form hizmeti eklenmez.
- [ ] 1., 7. ve 14. günde kayıt: kayıtlı testçi sayısı, çökme ve ANR, geri bildirim özeti (ad ve e-posta yazılmaz), açılan issue'lar. Google testçilerin gerçekten oynamasına da bakar.
- [ ] En az bir güncelleme yayımlanır: kurulu telefonda defter korunur. `docs/yayin.md`'deki durdurma adımı bu sürümde bir kez denenir.
- [ ] Bitti: son 14 gün kesintisiz ≥ 12 testçi, açık kritik hata yok.

### Task 15: Üretim başvurusu ve mağaza yayını (#46)

**Kullanıcı kendisi yapar:** başvuru formunu gönderir, yayını başlatır ve her basamağı kendisi ilerletir.

- [ ] Ajan başvuru yanıtlarının taslağını Görev 14 kayıtlarından yazar; uydurma rakam yoktur.
- [ ] Yayın kapısı: 4 Ocak geçti; iki ofis görseli pakette; NFR-01/02 telefonda ölçüldü; gizlilik sayfası açık; formlar güncel; `health` yeşil; 5651 alt düzenlemesine ve Play politika duyurularına yeniden bakıldı ve tarih yazıldı.
- [ ] %10 → %50 → %100. Etiket `app-v1.0.0`, `CHANGELOG`. Bitti: mağaza sayfasından kurulan uygulama açılır; #46 kapanır.

---

## Bölüm C: hesap ve eşitleme

**Kapı:** Karar 5 verilmiş ve KVKK dayanağı bir uzmana sorulmuş olmalıdır: Supabase ile standart sözleşme imzalanabiliyor mu, 13-17 yaş için veli onayı gerekir mi? Yanıt olumsuzsa Görev 16-19 başlamaz; oyun misafirle sürer.

### Task 10: Defter kopyası ve birleştirme, yerelde (#44, #84'ün denetim maddesi)

**Files:** Create `data/cloud/{cloud_copy,ledger_merge}.dart`; Test `test/data/cloud/{cloud_copy,ledger_merge}_test.dart`.

**Interfaces — Produces:**
```dart
/// gzip of a VACUUM INTO copy without `settings` rows and with an all-zero install id;
/// vacuumed a second time, so that no removed bytes stay in free pages.
Future<Uint8List> exportLedger(LedgerDatabase db);
/// Unpacks next to the ledger, checks, migrates, audits; the open ledger is not touched.
/// Writes [marketMarker], the column of the cloud row, into its `settings`.
Future<File> importLedger(Uint8List gz, Directory dir, {required String? marketMarker});   // throws CloudCopyInvalid, LedgerTooNew
class LedgerFacts { int cursorMs; int tradeCount; int? lastTradeMs; int cashKurus; int level; }
enum SyncStep { upload, download, ask, nothing, newMarket }
SyncStep decideSync({required bool deviceChanged, required bool deviceEmpty,
    required int? baseVersion, required int? cloudVersion, required MarketMatch market});
Future<void> mergeProgress(LedgerDatabase chosen, LedgerDatabase other);
```

- `veri-modeli.md` §10'daki tablo tablo JSON yerine dosya kopyası: tetikleyici sırasını taklit etmek gerekmez, eski şema mevcut göçle açılır.
- İçe alınan dosyada beklenen şema dışında tablo, tetikleyici ya da görünüm varsa reddedilir; `quick_check` ve A-1…A-14 temiz olmalıdır. Açılmış boyut 20 MB'ı geçemez.
- Seçilen kopya yerine konurken eldeki defter `archiveLedger(…, replaced)` ile saklanır. `level_shown`, `tour_done` ve `guest_warned` geri yüklenen deftere yazılır, eski pencereler yeniden çıkmaz.
- `market_marker` geri yüklenen deftere buluttaki sütundan yazılır. Yazılmazsa defter izsiz sayılır ve yanlış piyasayı benimser.
- Dışa verirken satırları silmek yetmez, eski baytlar boş sayfalarda kalır: `settings` ve `install_id` temizlendikten sonra kopya ikinci bir `VACUUM INTO` ile yeniden yazılır.
- `settings`: `cloud_version` (telefonun bildiği son bulut sürümü), `cloud_changed` (son yüklemeden beri oyuncu işi var).

- [ ] Başarısız testler:
  - Zarar kes, bekleyen fon emri ve temettüsü olan defter → dışa ver, içe al: bütün para tabloları satır satır aynı, paketteki `settings` boş, `install_id` farklı, `runAudit` boş. Açılmış paketin ham baytlarında eski `install_id` ve bir `settings` değeri aranır → yok.
  - Başka piyasanın, karşılaştırması `unknown` çıkmış kopyası → geri yüklemeden sonra kendi izini korur, sonraki karşılaştırma `other` verir.
  - Bir baytı değişmiş paket, fazladan tetikleyici, daha yeni şema → istisna, eldeki defter bayt bayt aynı.
  - `decideSync`: bulut yok → `upload`; sürüm tabana eşit ve telefon değişti → `upload`; sürüm tabana eşit ve telefon değişmedi → `nothing`; bulut ileride, telefon değişmedi → `download`; ikisi de değişti → `ask`; telefon boş → `download`; piyasa farklı → `newMarket`.
  - Telefon 9.957.858, bulut 10.250.000; telefon seçilir → 9.957.858; bulut seçilir → 10.250.000; toplam hiçbir durumda yok.
  - Telefon seviye 1 ve 2 ders, bulut seviye 2 ve 5 ders; telefon seçilir → seviye 2, birleşik dersler, zamanlar ≤ seçilen imleç, A-14 temiz. Aynı birleştirme iki kez → değişiklik yok.
  - 5.000 işlemlik defterin paketi ölçülür ve belgeye yazılır (sınır 2 MiB).
- [ ] Uygula. Commit: `feat(app): portable ledger copy and progress merge`.

### Task 16: Canlı proje ve Google ile giriş (#43)

**Kullanıcı kendisi yapar:** Supabase'te Frankfurt bölgesinde proje açar, yalnız Google sağlayıcısını etkinleştirir, anonim ve e-posta girişini kapalı tutar; Google Cloud'da izin ekranını, Android ve Web istemcilerini oluşturur (SHA-1: Play uygulama anahtarı ve yükleme anahtarı); proje adresini, `sb_publishable_…` anahtarını ve Web istemci kimliğini verir (gizli değildir). Gizli anahtarı ve istemci gizini kimseye göndermez. Göç dosyasını kendi oturumuyla uygular.

**Files:** Modify `config/game.json`, `sync_config.py`, `pubspec.yaml`, `profile_screen.dart`, `platform_config_test.dart`; Create `cloud_controller.dart`, `data/cloud/cloud_store.dart`, `ui/profile/account_section.dart`; Test `test/ui/account_section_test.dart`, `test/data/cloud/cloud_store_test.dart`.

- Profil'de "İlerlemeni sakla: Google ile giriş". Hiçbir ekran girişi zorlamaz. Düğmeden önce aydınlatma metni ve bağlantısı görünür. Yalnız `openid` ve `email` istenir.
- Google kimlik belirteci ad ve fotoğraf taşıyabilir. Canlı denemede `auth.users` ve `auth.identities`'te ne kaldığına bakılır; kalıyorsa kayıt anında silen tetikleyici göçe eklenir. Silinemiyorsa veri güvenliği formunda bildirilir.

- [ ] Başarısız testler: `sync_config` `sb_secret_` ile başlayan ya da rolü `service_role` olan anahtarı reddeder; girişsiz açılışta hiçbir Supabase isteği yok; iptal edilen giriş hata göstermez; giriş başarısızsa defter ve işlem aynen sürer; çıkış telefondaki defteri silmez; izinler hâlâ yalnız `INTERNET` (paket yeni izin eklerse her biri gerekçesiyle listeye girer, `AD_ID` asla).
- [ ] Uygula. Commit: `feat(app): optional sign-in with Google (Closes #43)`.

### Task 17: Eşitleme (#44)

**Files:** Modify `cloud_controller.dart`, `account_controller.dart`; Create `ui/profile/conflict_dialog.dart`; Test `test/ui/{cloud_sync,conflict}_test.dart`.

- Yükleme: arka plana geçerken ve son değişiklikten 60 saniye sonra. Yalnız oyuncu işi (emir, ders) "değişti" sayılır; yakalama iki telefonda aynı sonucu verdiği için sayılmaz. İşlem hiçbir zaman ağı beklemez.
- Çakışma penceresi iki kopyayı yan yana yazar: toplam değer, unvan, son işlem zamanı. "Bu telefon" / "Hesabındaki" / "Sonra karar ver". Hangisinin kazandırdığı söylenmez, hazır seçim yoktur. "Sonra" seçilirse yükleme durur, oyun sürer.
- Profil: "Son yedek: 25.12 14:05" ya da "Yedeklenemedi, ilerlemen telefonunda".

- [ ] Başarısız testler (yerel Supabase'e karşı entegrasyon ve sahte ağ): misafir 10 × 42,10 almış, giriş → bulutta sürüm 1; temiz telefonda giriş → nakit `9957858`, 10 adet; yokken tetiklenen zarar kes bir kez uygulanır ve özet çıkar. Çevrimdışı 3 işlem → bağlantıda tek yükleme. Araya başka telefonun yüklemesi girer → 0 satır, `ask`. Yükleme yarıda kesilir → sürüm bir kez artar. İndirme denetimden geçmezse defter değişmez. Duraklatılmış proje (540 ve zaman aşımı) → oyun etkilenmez.
  - İki telefon da ilk yüklemeyi yapar → ikincisi `23505` alır, bu da `ask`'a götürür.
  - Yükleme sunucuda kaydedilir ama yanıt kaybolur → yeniden deneme buluttaki baytları bekleyen yüklemeyle karşılaştırır; aynıysa oyuncuya kendi kopyası sorulmaz.
- [ ] İki emülatörle elle: iki telefonda ayrı işlem, seçim, eski kopyanın `ledger-replaced-1/` içinde durduğu. Commit: `feat(app): back up and restore progress (Closes #44)`.

### Task 18: Hesap silme, KVKK, politika güncellemesi (#55)

**Files:** Create `ui/profile/delete_account_screen.dart`, `web/hesap-sil.html`; Modify `web/gizlilik.html`, `docs/{yayin,guvenlik}.md`; Test `test/ui/delete_account_test.dart`, `supabase/tests/delete_test.sql`.

- Uygulama içi: ne silineceği yazılır, bir kez sorulur, `delete_my_account()` çalışır, oturum kapanır. Telefondaki oyun misafir olarak sürer.
- Web: oyunun adı, hangi verinin silindiği ve silme isteğinin gönderileceği adres. Kullanıcı isteği gönderenin e-postasıyla eşler ve 30 gün içinde kendisi siler; adım adım yönerge runbook'tadır.
- Politika ve aydınlatma: e-posta, kullanıcı kimliği, oyun ilerlemesi; amaç; Supabase ve Google; Frankfurt; aktarım dayanağı (uzman yanıtına göre); saklama: hesap silinene kadar; haklar.

- [ ] Başarısız testler: silmeden sonra kullanıcıya ait `auth.users`, `auth.identities`, `progress_copies` satırı 0; ağ yoksa hesap silinmiş gösterilmez; silme sonrası defter aynı; silinen hesabın eski oturumu yazamaz; iki sayfada zorunlu başlıklar var.
- [ ] Commit: `feat(app): delete the account and its data (Closes #55)`.

### Task 19: Duraklama önlemi ve hesaplı sürüm (#54)

**Files:** Create `.github/workflows/cloud-ping.yml`; Modify `docs/{runbook,yayin}.md`; Test `engine/tests/test_workflows.py`.

- Günde 4 kez, yayımlanabilir anahtarla tek hafif veritabanı sorgusu (`ping()` işlevi, veri döndürmez). Art arda 2 hata `incident` issue'su açar. Kaynak kesin eşik vermez, "günde birkaç istek genellikle yeter" der.
- Runbook: duran projeyi açma (kullanıcı, panelden), 1 yıl sınırı, ücretsiz planda yedek olmadığı. Asıl kopya telefonda olduğu için bulut kaybı parayı silmez. Pro'ya geçme ölçütü: ayda bir duraklama ya da sınırların %70'i.

- [ ] Başarısız testler: iş akışında `sb_secret_` yok, `permissions` en az, action'lar SHA'ya sabit; `ping()` satır döndürmez ve tabloya erişim vermez.
- [ ] Sürüm `1.1.0`: **kullanıcı** veri güvenliği formunu (e-posta, kullanıcı kimliği, uygulama etkinliği; aktarımda şifreli; silme bağlantısı) günceller, önce kapalı teste yükler, sonra %10'dan başlar. Bitti: temiz telefona geri yükleme mağaza sürümünde denenmiştir. Commit: `ci(cloud): keep the free project awake (Closes #54)`.

### Task 20: Faz kapanışı

- [ ] `docs/{plan,gereksinimler,guvenlik,mimari,veri-modeli,test-stratejisi}.md`, `README.md`, `CLAUDE.md`, `CHANGELOG.md`. `tasarim.md`'deki Firebase satırına ADR notu. #21'e: lig, yerel deftere ve cihaz saatine güvenemez. #84'ün kalan maddeleri backlog'da durur.
- [ ] Tam doğrulama, kod incelemesi, backlog gözden geçirme. C ertelenirse FR-14, #43, #44, #54, #55 açık kalır ve faz "B bitti" diye kapanır.

---

## Gereksinim, issue ve MASVS-L1 kontrol listesi

- [ ] **FR-13** kayıtsız oynama, bir kez uyarı (0, 5) · **FR-14** hesap ve geri yükleme (10, 16, 17) · **FR-15** tur ve özet (3, 4, 5) · **NFR-07** en az veri (7, 9, 16, 18) · **NFR-08** 13+ (8, 13) · **NFR-12** API 24 (0, 6, 11).
- [ ] **Issue:** #43 (5, 16) · #44 (9, 10, 17) · #45 (3-5) · #46 (7, 8, 13-15) · #54 (19) · #55 (7, 18) · #56 (8) · #71 (6) · #19 (12) · #81 (2) · #83 (1) · #84 (yalnız geri yükleme denetimi: 10; saat kararı: yukarıdaki tablo) · #21 bu fazda çözülmez, not düşülür (20).
- [ ] **Depolama:** arşivler ve bulut kopyasının geçici dosyası uygulamanın özel klasöründe; geçici dosya iş bitince silinir. Oturum belirteci özel klasörde, yedek dışı. (1, 10, 16)
- [ ] **Ağ:** yalnız HTTPS; yeni adresler yalnız Supabase projesi ve Google girişi. (16)
- [ ] **Kimlik ve yetki:** RLS her tabloda ve testli; gizli anahtar pakette ve depoda yok, betik denetler. (6, 9, 16)
- [ ] **Platform:** izinler listeyle denetlenir, `AD_ID` yok, sürüm derlemesi `debuggable` değil. (6)
- [ ] **Gizlilik:** günlükte e-posta, belirteç, kullanıcı kimliği, bakiye yok; politika uygulama içinde ve webde aynı. (7, 16, 18)
- [ ] **İmza:** Play App Signing; yükleme anahtarı depo dışında, kaybolursa Play'den sıfırlanır. (6, 13)

## Riskler

| # | Risk | Önlem |
| --- | --- | --- |
| P1 | Google oyunu finans uygulaması sayıp kuruluş hesabı ister | Oyun türü, açık metin, "finansal özellik yok" bildirimi, adda finans hizmeti çağrışımı olmaması. Yine isterse yayın durur ve kullanıcıya sorulur |
| P2 | 12 testçi bulunamaz ya da biri ayrılır (R9) | 16 davet, bugünden başla, 7. gün sayımı |
| P3 | Kimlik doğrulama ya da inceleme uzar | Hesap şimdi açılır; tarihler "en erken"dir |
| P4 | Model geçişi kayar | 4 Ocak kapısı geçişten 7 gün sonraya bağlıdır, sabit tarih değildir |
| P5 | Yurt dışı aktarım için dayanak kurulamaz | C başlamaz; oyun hesapsız tamdır |
| P6 | Misafir ilerlemesini kaybeder ve kızar | Bir kez uyarı, Profil'de kalıcı bilgi, mağaza metninde cümle |
| P7 | Supabase durur ya da kapanır | Telefon esastır; ping, runbook |
| P8 | Ortak ekranlarda çakışan işler | A3 sırayla yürür; "Yapılıyor ≤ 2" sınırı geçerlidir, fazlası için onay istenir |

## Belgelerde bulunan çelişkiler

1. ADR-0008 ve FR-13 misafire sunucuda anonim kimlik verir; `tasarim.md` yalnız "kayıt olmadan oynanır" der. → ADR-0013.
2. `CLAUDE.md` ve `guvenlik.md` `anon` anahtarını yazar; Supabase onu 2027 başında kaldırıyor. → Görev 16, 20.
3. `tasarim.md` "Google ya da e-posta" der; hazır e-posta göndericisi yalnız proje ekibine gönderir. → Karar 5.
4. ADR-0008 "yayından sonra ücretli plana geçilir" der; hesap ilk yayında yoksa gerekmez. → Görev 19'daki ölçüt.
5. #71 "Faz 8" der; plan 7 fazdır. → Görev 6.

## Kararlar

Yalnız kullanıcının verebileceği kararlar. 1-4 Bölüm B'den önce, 5-6 Bölüm C'den önce gerekir. **Bölüm A, plan onayıyla hemen başlayabilir.**

1. **Kapalı test ve ilk mağaza sürümü hesapsız mı çıksın?** Öneri: evet, hesap sonraki sürümde. Neden: hiç kişisel veri toplanmaz, para ve hukuk işi azalır, yayın hesap hatasına takılmaz. Yoksa: test Bölüm C'yi ve KVKK dayanağını bekler; en iyi hâlde haftalarca gecikir.
2. **Oyunun adı (#19)?** Öneri: içinde "Borsa" geçmeyen kısa bir ad, örneğin **Plaza Yolu**; alt başlık "kurgusal borsa oyunu" olur. Neden: büyüyen ofisi anlatır ve finans hizmeti sanılma riskini azaltır. Adın boş olduğu henüz denetlenmedi (Görev 12). Yoksa: geçici adla kapalı test açılabilir, ama mağaza yayını bekler.
3. **Play hesabı kişisel mi olsun?** Öneri: evet. Neden: 25 dolar dışında masraf ve şirket gerekmez. Bedeli: yasal adın, ülken ve iletişim e-postan mağazada herkese görünür; 12 testçi şartı uygulanır. Yoksa: kuruluş hesabı kayıtlı bir kuruluş ister.
4. **Kapalı test, iki ofis görseli bitmeden başlasın mı?** Öneri: evet; test sırasında güncellemeyle gelsin, mağaza yayını onları beklesin. Neden: 14 günlük süre erken başlar; 2. seviyeye çoğu oyuncu 1-3 haftada ulaşır. Yoksa: test görsellerin çizimini ve onayını bekler.
5. **Hesap yapılacaksa yalnız Google ile mi?** Öneri: evet, ücretsiz planla başla. Neden: e-postayla giriş ayrı bir gönderici hizmeti ve çoğu zaman alan adı ister; parola ve sıfırlama ekranları da eklenir. Yoksa: e-posta aynı sürümde gelir, iş ve masraf artar. Ücretli plan (ayda 25 dolar) yalnız Görev 19'daki ölçütle sorulur.
6. **İki telefonda farklı ilerleme varsa kim seçsin?** Öneri: oyuncuya sorulsun; para tek kopyadan gelsin, unvan ve dersler birleşsin. Neden: "son yazan kazanır" bir telefondaki haftaları sessizce silebilir. Yoksa: en son işlem yapılan kopya kendiliğinden seçilir, öbürü telefonda saklanır.
