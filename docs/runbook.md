# İşletme el kitabı (runbook): yayın hattı

"Yayın durdu, ne yaparım?" sorusunun cevabı. Her olay: belirti, teşhis, düzeltme, doğrulama.
Bu sayfa var olan davranışı anlatır; kaynak: `.github/workflows/`, `scripts/incident.sh`, `engine/market_engine/` (`cli.py`, `fetch.py`, `health.py`, `drill.py`). Hattın tasarımı: [plan.md](plan.md) > Faz 3, [ADR-0003](adr/0003-encrypted-state-in-repo.md), [guvenlik.md](guvenlik.md).

Sorun piyasa verisinde değil de mağazadaki uygulamadaysa: 16.

İlk kez canlıya alıyorsan doğrudan 14. bölüme (İlk canlıya alma) git.

Komutlar depo kökünden, Git Bash'te çalışır; Python için `engine/.venv/Scripts/python` kullanılır. Gizli değerleri (`MARKET_SEED`, `STATE_KEY`, `SIGNING_KEY`) sohbete, loga ya da issue'ya yapıştırma; yalnız kendi terminalinde, parola yöneticisinden ver.

## 1. Kısa harita

| Parça | Ne yapar |
| --- | --- |
| `publish.yml` | Her 6 saatte (`17 */6 * * *`) ve elle çalışır. Sıra (değişmez): `fetch` (canlı siteyi indir + doğrula) -> `advance` -> `verify` -> gizlilik sayfasını ekle -> Pages'e dağıt -> durumu `engine-state` dalına commit'le (`state/engine.state.enc`). |
| `genesis.yml` | Yalnız elle; ilk piyasayı (ya da `force` ile yenisini) üretir. |
| `health.yml` | 2 saatte bir (`47 */2 * * *`): manifest imzalı ve en çok 8 saat eski mi (`check`). |
| `restore-drill.yml` | Ayda bir ve elle: yedeğin geri yüklenebildiğini kanıtlar (bkz. 7). |
| `incident` issue'su | Tek açık issue; hat bozulunca açılır ya da yorum alır (bkz. 2). |

Gizlilik sayfası (`web/gizlilik.html`) imzalı dosyalardan değildir ve yayını durduramaz. Adım kırmızı çarpı alsa da çalışma sürer; o yayında sayfa bulunmaz, nedeni çalışmanın uyarısında yazar. Yer tutucusu kalan sayfa bilerek atlanır. Düzeltme: `scripts/privacy_page.py --release` nedeni söyler; PR'dan sonra `publish.yml`'i yeniden çalıştır. `verify`, sayfanın bulunduğu bir klasörü "unlisted files present" diye reddeder; canlı siteyi `fetch` ile indir.

Sıra değişmezi: **yayın durumun önünde kalabilir (güvenli), arkasında kalamaz**. Yayın durumun gerisindeyse motor çıkış kodu 3 ile durur.

Çıkış kodları: 0 tamam; 2 eksik/geçersiz ortam değişkeni ya da argüman; 3 durum/önceki yayın okunamıyor, imza ya da özet bozuk, site erişilemez, `MARKET_SEED` durumla uyuşmuyor, yayın durumun gerisinde; 4 yayın bayat (`check`); 5 geri yükleme denemesi tutmadı (`drill`).

## 2. Olay (`incident`) issue'su nasıl çalışır

- Etiket `incident`; aynı anda tek açık issue. Hat bozukken yeni issue açılmaz, açık olana "Still failing" yorumu eklenir.
- Açan/yorum yazanlar: `health.yml` (veri bayat, erişilemez ya da yanlış imzalı) ve `publish.yml`'in `incident` işi (yayın başarısız ya da iptal, ör. zaman aşımı).
- Kapatan yalnız `health.yml`'dir ve yalnız **son hatadan sonra üretilmiş** taze, doğru imzalı veri görünce (`generated_at_ms` > issue'nun son güncellemesi). Elle kapatma gerekmez; kapatırsan ve sorun sürüyorsa bir sonraki başarısız denetim yeni issue açar.
- Eşiğe (8 saat) yakın cron gecikmeleri bir açılıp kapanma çiftine yol açabilir; tek başına alarm sayılmaz.
- İlk bakış: issue'daki `Run:` bağlantısı, sonra 3-5 arası ilgili bölüm.

## 3. Yayın durdu (çıkış 3, 2 ya da başka hata)

Belirti: `Publish` çalışması kırmızı, `incident` issue'su açık.

Teşhis: çalışmanın logunda hangi adım kırıldığına ve `error:` satırına bak.

| `error:` metni / adım | Anlamı | Git |
| --- | --- | --- |
| `fetch` adımı: `download failed`, `HTTP 5xx` | Pages erişilemiyor | 11 |
| `fetch`/`verify`: `signature does not match the data`, `file ... does not match its hash`, `... is missing`, `unlisted files present`, `manifest or its signature is unreadable` | Canlı dosyalar değişmiş ya da anahtar uyuşmuyor | 4 |
| `advance`: `behind the state file` | Yayın durumun gerisinde | 3.1 |
| `advance`: `has no record of it` | Durum model geçişini eski modelle aşmış | 15 |
| `advance`: `the ... made again ... differ` (fiyat, mum, haber, bilanço, temettü ya da fon) | Yeniden üretilen veri yayımlanandan farklı | 15 |
| `advance`: `published tick window ... is missing` ya da `... is unreadable` | Yayının bir fiyat dosyası eksik ya da bozuk | 4 |
| `advance`/`drill`: `LIVE_SCHEDULE ...` (çıkış 2 ya da 3) | Geçiş çizelgesi hatalı: an pencere başında değil, sıra yanlış ya da model yok | 15 |
| `advance`: `unsupported state version: 3 (expected 2; ...)` | Eski bir `Publish` "Re-run" ile çalıştırılmış; mesajdaki `genesis` önerisine uyma | `gh workflow run publish.yml --ref main` |
| `advance`: `MARKET_SEED does not match` | Tohum yanlış/kayıp | 5 |
| `advance`: durum çözülemiyor (GCM) | `STATE_KEY` yanlış/kayıp ya da durum bozuk | 5, 9 |
| `... environment variable ... missing or empty` (çıkış 2) | Secret tanımlı değil | 6 (secret'ı ekle), sonra yeniden çalıştır |
| Çalışma iptal (zaman aşımı) | Ağ/yarış | Yeniden çalıştır (3.2) |
| `deployment-retry` adımı: `No artifacts named "github-pages" were found` | Pages dağıtımı yüklenen paketi iki denemede de göremedi (actions/deploy-pages#451); durum commit'lenmedi, veri kaybı yok | Yeniden çalıştır; tekrarlarsa githubstatus.com |

"Yeniden çalıştır" her zaman `gh workflow run publish.yml --ref main` demektir; GitHub'ın "Re-run" düğmesini kullanma (15).

Her düzeltmeden sonra doğrulama: `gh workflow run publish.yml --ref main`, çalışmanın yeşil bittiğini izle, sonra
`engine/.venv/Scripts/python -m market_engine check` (çıkış 0, `ok: fresh`).

### 3.1 Çıkış 3: yayın durumun gerisinde

Neden: `engine-state` canlı yayından ilerde (ör. canlı site eski bir sürüme döndü ya da dal elle ilerletildi). Normal akışta olmaz, çünkü durum yalnız dağıtımdan sonra commit'lenir.

1. Canlı yayının zamanını al:
   ```
   engine/.venv/Scripts/python -m market_engine fetch --out live-site
   engine/.venv/Scripts/python -c "import json; print(max(w['end_ms'] for w in json.load(open('live-site/manifest.json'))['windows']))"
   ```
2. `engine-state` geçmişinde, `state: advance to <zaman>` mesajı bu değerden **büyük olmayan** en yeni commit'i bul:
   `git clone --branch engine-state https://github.com/erenbag/stock-market-game.git state-repo`
   `git -C state-repo log --format='%h %ad %s' --date=iso -- state/engine.state.enc`
3. Aday durumu dene (`MARKET_SEED` ve `STATE_KEY` kabuğa 6.1'deki gizli istemle verilir, iş bitince `unset`):
   `git -C state-repo show <sha>:state/engine.state.enc > candidate.enc`
   `engine/.venv/Scripts/python -m market_engine drill --state candidate.enc --site live-site` -> `ok: ... identical`.
4. Dalı o duruma döndür (geçmişi silmeden): `git -C state-repo checkout <sha> -- state/engine.state.enc`, commit'le (`state: restore <sha>`), sonra `git -C state-repo push origin HEAD:engine-state`. (`engine-state` dalı force push ve silmeye karşı korunur (14, adım 5); normal bir commit'le geri yükleme bu korumadan etkilenmez, push senin kimliğinle yapılır.)
5. `publish.yml`'i elle çalıştır (yukarıdaki doğrulama). Yayın ileri sarılır, motor eksik pencereleri aynı değerlerle yeniden üretir.

Sorun sürerse 9'a bak; sonucu issue'ya yaz.

### 3.2 Zaman aşımı ya da yarım kalan çalışma

Durum yalnız dağıtım başarılıysa commit'lenir; çalışma yarıda kalırsa yayın durumun önünde ya da eşit kalır, bu güvenlidir. Çalışmayı yeniden çalıştırmak yeterlidir. Çalışma *iki ardışık çalışmanın çakışması* nedeniyle (bir çalışma dağıtım yaparken ötekinin `fetch`'i) çıkış 3 verirse de aynı şekilde yeniden çalıştır.

## 4. İmza hatası

Belirti: `fetch`, `verify` ya da `check` çıkış 3, mesajda imza ya da özet; `Health` kırmızı.

Teşhis:
- `curl -s https://erenbag.github.io/stock-market-game/manifest.json | head -c 300` ve `.../manifest.sig`: dosyalar var mı, imza base64 mi?
- `engine/.venv/Scripts/python -m market_engine fetch --out live-site` hangi dosyada (özet/imza) kırılıyor?
- `config/game.json` > `data_public_key` doğru açık anahtar mı (`new_secrets.py` gerçek anahtarı yazar; yer tutucu `AAAA...` kalmamalı) ve `SIGNING_KEY` secret'ının eşi mi?

Düzeltme:
- Secret ya da config yanlışlıkla değiştiyse: doğru çifti geri koy (parola yöneticindeki kopya). Config'i değiştirdiysen `engine/.venv/Scripts/python scripts/sync_config.py` çalıştır, PR ile birleştir.
- Sorun yalnız canlı dosyalardaysa (değiştirilmiş ya da yarım dağıtım): `publish` önce canlı siteyi doğrular ve geçemezse durur; bozuk canlı siteyi atlayıp yeniden yayınlayan bir komut **yoktur**. `engine-state`'in sağlam olduğunu 12. adım 3'teki `drill`'le doğrula, issue aç (`area:pipeline`, `prio:high`), kullanıcıya haber ver. Tek var olan yol `genesis --force`'tur (piyasa sıfırlanır, bkz. 9); kullanıcı onayı şart.
- Anahtar gerçekten döndürülecekse 8.

Doğrulama: `fetch` ve `check` çıkış 0.

## 5. Tohum (`MARKET_SEED`) uyuşmuyor ya da kayıp

`MARKET_SEED` lansmandan sonra **asla** değişmez (durum, tohumun parmak izini taşır). Yanlış girildiyse parola yöneticisindeki değeri geri koy. Kayıpsa: bkz. 9.

## 6. Secret'lar

- Üç secret (`MARKET_SEED`, `STATE_KEY`, `SIGNING_KEY`) `github-pages` **environment** secret'ıdır (ortam yalnız `main`'e açık). `pull_request` olaylarında secret yoktur.
- Üretim ve yükleme tek komutla, **kendi terminalinde** (sohbette ya da başkasının oturumunda değil): `engine/.venv/Scripts/python scripts/new_secrets.py [--repo SAHIP/DEPO] [--signing-only] [--force --reset-market] [--dry-run]`.
  1. Ön denetim: `gh api user` (oturum) ve `gh api repos/<depo>/environments/github-pages` (ortam); biri yoksa çıkış 2 (`gh auth login`; ortam yoksa Pages kaynağını GitHub Actions yap, ortam `main`-only dal kuralıyla oluşur; elle, dal kuralsız ortam oluşturma).
  2. Üç değeri üretir ve her birini `gh secret set NAME --env github-pages --repo ...` komutuna **stdin** ile verir (komut satırına, ortama ya da dosyaya yazmaz).
  3. Yalnız üçü de yüklendikten sonra açık anahtarı `config/game.json` > `data_public_key` alanına yazar ve `sync_config.py` çalıştırır.
  4. Üç değeri **bir kez** ekrana basar: hemen parola yöneticisine kaydet. `STATE_KEY` ya da `MARKET_SEED` kaybolursa piyasa sürdürülemez (9).
  5. Ardından `config/game.json` ve üretilen Dart dosyasını (`app/lib/config/game_config.g.dart`) PR ile `main`'e al.
- `--dry-run`: değerleri üretip doğrular, hiçbir şey yüklemez ya da yazmaz; yalnız açık anahtarı basar.
- Gerçek bir `data_public_key` varken (yani canlı piyasa varken):
  - düz çalıştırma reddedilir (çıkış 2) ve `--signing-only`'yi gösterir;
  - `--force` tek başına reddedilir (çıkış 2): "canlı piyasayı sıfırlar";
  - `--force --reset-market` üç secret'ı da yeniler (`MARKET_SEED` dahil, piyasa sıfırlanır; bkz. 9);
  - `--signing-only` yalnız `SIGNING_KEY`'i yükler, `data_public_key`'i günceller, `sync_config` çalıştırır ve yalnız o değeri basar (`--force`/`--reset-market` ile birlikte reddedilir). İmza anahtarı rotasyonu budur (8).
- Çıkış kodları: 0 tamam; 2 ön denetim ya da bayrak reddi; 3 yükleme ya da yükleme sonrası adım başarısız:
  - yükleme başarısız: `config/game.json` değişmez, hangilerinin yüklendiği yazılır; sorunu giderip yeniden çalıştır (yüklenenlerin üzerine yazılır, yeni değerler üretilir);
  - yükleme sonrası adım (config yazma, `sync_config`) başarısız: secret'lar **yüklenmiştir**, değerler yine bir kez basılır (hemen kaydet); stderr hangi adımın kırıldığını, config'in güncellenip güncellenmediğini ve toparlamayı (`engine/.venv/Scripts/python scripts/sync_config.py`) söyler.
- Ayrı ayrı yükleme gerekirse: `gh secret set NAME --env github-pages` (değeri istemde yapıştır, komut satırına yazma).
- Sohbete, loga, issue'ya yapıştırma. Sızdığını düşünürsen 8 ya da 9'a geç.

### 6.1 Yerel kabukta secret gerekirse (drill, aday durum denemesi)

`MARKET_SEED` ve `STATE_KEY` yalnız parola yöneticisinden, kabuğa **gizli istemle** alınır; `export NAME=değer` yazma (kabuk geçmişine girer):
```
read -rs MARKET_SEED && export MARKET_SEED
read -rs STATE_KEY && export STATE_KEY
# ... komutlar ...
unset MARKET_SEED STATE_KEY
```
İşin bitince `unset` et ve terminali kapat.

## 7. Geri yükleme denemesi (restore drill)

Yedek, `engine-state` dalının commit geçmişidir. `restore-drill.yml` ayda bir (`29 5 3 * *`) ve elle (`commits_back`, 1-200, varsayılan 4 = yaklaşık bir gün) çalışır: N commit önceki durumdan canlı sitenin tick pencerelerini yeniden üretir ve dosyaları **bayt bayt** karşılaştırır; son durumun (HEAD) tarihe kadar yeniden üretildiğini de doğrular. Yalnız okur: imzalamaz, dağıtmaz, commit'lemez.

- Çıkış 5: eşleşme yok, yedek güvenilmez; issue aç (`area:pipeline`, `prio:high`) ve nedenini bulmadan durum dalına dokunma.
- Çıkış 3 sahte alarm olabilir: `fetch` sırasında bir `publish` dağıtım yaptıysa durum/yayın uyuşmaz; yeniden çalıştır.
- `HEAD~N` geçmişte bir `genesis --force` yeniden tohumlamasını aşıyorsa mesaj yanıltıcı (seed mismatch, çıkış 3) olur; daha küçük `commits_back` dene.
- Her drill çalışması `github-pages` ortamında bir dağıtım kaydı bırakır; beklenen davranıştır.
- Elle deneme: `gh workflow run restore-drill.yml --ref main -f commits_back=4`. İlk canlıya almadan hemen sonra geçmiş kısadır: `commits_back=1` kullan (14, adım 4).
- Model geçişi (15) drill'i bozmaz: geçişten önceki bir durum, geçiş anında kendiliğinden yeni modele geçer. Geçişten sonra çıkış 5 görürsen önce koddaki geçiş anının durumda yazılı anla aynı olduğuna bak.

## 8. `SIGNING_KEY` sızdı ya da döndürülecek

Uygulama açık anahtarı gömülü taşır (pin): anahtar değişince dosyaları yalnız yeni anahtarı tanıyan uygulama sürümü kabul eder.

- **Planlı rotasyon:** yeni anahtar çifti ancak `--signing-only` yüklemesiyle oluşur (`--dry-run` özel anahtarı vermez), bu yüzden uygulamayı önceden hazırlamak şu an mümkün değil: yeni anahtarı tanıyan sürümü yüklemeden hemen sonra yayınla; arada eski sürümler yeni dosyaları reddeder. Önceden üretme seçeneği [#63](https://github.com/erenbag/stock-market-game/issues/63) kapsamında.
- **Sızıntı:** eski sürümlerin reddetmesi istenen sonuçtur; saldırgan sahte ama geçerli imzalı dosya yayınlayabilir (yayın için ayrıca Pages dağıtım yetkisi gerekir). Hızlı davran. Geçici çözümdeki `fetch --public-key <ESKİ>` sızan anahtara bir çalışma boyunca güvenir: köprü publish'ten önce canlı siteye `drill` çalıştır (çıkış 0 olmalı); şüphe varsa köprü yerine `genesis --force` kullan.

Adımlar:
Kesinti **`SIGNING_KEY` yüklendiği anda** başlar: `publish`'in `verify --out site` adımı yeni anahtarla imzalanan kendi çıktısını `config`'teki ESKİ açık anahtarla denetler, dağıtımdan önce çıkış 3 verir. Config PR'ı merge olduktan sonra da `fetch`, eski anahtarla imzalı canlı siteyi YENİ anahtarla denetler ve yine kırılır. Yani "ilk başarılı publish'te kendiliğinden düzelir" **yanlıştır**; geçici çözüm (`fetch --public-key <ESKİ>`) ya da `genesis --force` şarttır. Sağlık issue'su açılması beklenir.

Önerilen sıra:
1. Hazırla (henüz yükleme yok): (a) yeni açık anahtarlı `config/game.json` + Dart PR'ı (önce `--dry-run` ile dene; gerçek anahtar yükleme sonrası belli olur, bu yüzden PR'ı yükleme çıktısından sonra aç ama hazır tut), (b) `publish.yml`'deki `fetch` adımına `--public-key <ESKİ_ACIK_ANAHTAR>` ekleyen geçici PR (bu, `test_workflows.py`'deki "`--public-key` yok" kuralını da geçici olarak değiştirir).
2. Kendi terminalinde `engine/.venv/Scripts/python scripts/new_secrets.py --signing-only`. Yalnız `SIGNING_KEY` yenilenir, `data_public_key` yazılır, `sync_config` çalışır; `MARKET_SEED` ve `STATE_KEY`'e dokunmaz. Basılan değeri parola yöneticisine kaydet.
3. Config PR'ını ve geçici çözüm PR'ını hemen merge et; bir `publish` çalıştır. Başarılı publish bütün siteyi yeni anahtarla yeniden imzalar.
4. Geçici çözüm PR'ını geri al. Alternatif: `genesis --force` (piyasa sıfırlanır, bkz. 9). Kalıcı çözüm: [#63](https://github.com/erenbag/stock-market-game/issues/63).
5. Doğrulama: `fetch` ve `check` çıkış 0; `health` issue'yu kapatır; uygulama sürümü yayında.

`STATE_KEY` döndürme: **henüz desteklenmiyor**. Durumu yeni anahtarla yeniden şifreleyen komut yok ([#62](https://github.com/erenbag/stock-market-game/issues/62)). Anahtar sızarsa tek var olan yol `genesis --force` (yeni piyasa). Not: repo açık olduğundan eski `engine-state` commit'leri eski anahtarla her zaman açılabilir kalır; geçmiş durumlar zaten gelecek fiyatlar için kullanışlıdır (bkz. ADR-0003).

## 9. Kayıp secret

| Kayıp | Sonuç | Çare |
| --- | --- | --- |
| `STATE_KEY` | Durum okunamaz (çıkış 3); kurtarılamaz | `genesis --force`: yeni piyasa |
| `MARKET_SEED` | Parmak izi uyuşmaz; kurtarılamaz | `genesis --force`: yeni piyasa |
| `SIGNING_KEY` | Yayın imzalanamaz | Yeni anahtar, bkz. 8 (veri/durum etkilenmez) |

`genesis --force` piyasayı **sıfırlar**: eski fiyat geçmişi ve oyuncuların konumları anlamını yitirir. Yalnız son çare olarak ve kullanıcı onayıyla:
1. Önce parola yöneticisini ve eski cihaz kopyalarını ara; secret'lar bir kez kaybolunca kurtarılamaz.
2. Yeni değerleri üret ve yükle: `engine/.venv/Scripts/python scripts/new_secrets.py --force --reset-market` (6; piyasa sıfırlanacağı için yalnız bu durumda).
3. `gh workflow run genesis.yml --ref main -f launch=<ISO, 00/06/12/18 UTC'ye hizalı> -f confirm=GENESIS-FORCE -f force=true` (isteğe bağlı `history_days`, 1-3650, varsayılan 365). `confirm` tam olarak `GENESIS-FORCE` olmalı.
4. Genesis ve publish aynı `publish` eşzamanlılık grubunu paylaşır; GitHub grup başına yalnız **bir** bekleyen çalışma tutar, bu yüzden bekleyen bir genesis, sonradan gelen zamanlanmış `publish` ile **değiştirilebilir**. Genesis'i 00/06/12/18 saatlerinin `:17`'sinden uzakta başlat ve gerçekten çalıştığını kontrol et (Actions listesinde yeşil `Genesis`).
5. Doğrulama: `fetch` ve `check` çıkış 0; bir sonraki `publish` yeşil.

## 10. Zamanlama durdu (60 gün kuralı)

Belirti: `Publish` hiç çalışmıyor (Actions'ta en son çalışma eski); README'deki `health` rozeti ve issue'lar da sessiz olabilir, çünkü `health.yml` de zamanlanmıştır ve aynı kuralla kapanabilir. Bu yüzden ayda bir (drill ile aynı zamanda) Actions sekmesine bak.

Neden: GitHub, 60 gün depo hareketi olmayan public repolarda zamanlanmış workflow'ları kapatır. Plan, `engine-state` commit'lerinin hareket sayılacağını varsayar; bu doğrulanmadı. Yayın durursa durum commit'i de durur.

Düzeltme: Actions sekmesinde ilgili workflow için "Enable workflow", ya da
`gh workflow enable publish.yml`, `gh workflow enable health.yml`, `gh workflow enable restore-drill.yml`; sonra `gh workflow run publish.yml --ref main`.
Doğrulama: çalışma yeşil, `check` çıkış 0, `health` bir sonraki çalışmada issue'yu kapatır. Yayın 8 saatten uzun durduysa (veri bayat) oyuncular geçmiş penceredeki son fiyatları görür; durum arkada kalmadığı için hat kendiliğinden toparlar.

## 11. Pages kapalı ya da erişilemiyor

Belirti: `fetch` ve `check` `download failed`/`HTTP 5xx` ile çıkış 3; `Health` kırmızı, `Publish` `fetch` adımında kırmızı.

- `https://www.githubstatus.com/`'a bak. Bizim tarafta yapılacak bir şey yok.
- `publish` `advance`'tan önce düştüğü için durum ilerlemez; yayın hiçbir zaman durumun gerisinde kalmaz.
- Pages geri gelince `gh workflow run publish.yml --ref main`; sonra `check` çıkış 0. `incident` issue'su bir sonraki başarılı `health` çalışmasında kapanır.
- Pages ayarı (kaynak: GitHub Actions) değiştiyse repo ayarlarına bak; ayarı yalnız kullanıcı değiştirir.

## 12. `engine-state` bozuldu

Belirti: `advance` durumu çözemiyor (GCM doğrulaması, çıkış 3) ya da dosya/dal yok.

1. Sorun anahtarda mı? `STATE_KEY`'in parola yöneticisindeki değerini kontrol et (9). Anahtar doğruysa dosya bozuktur.
2. Son sağlam commit'i bul: `git clone --branch engine-state https://github.com/erenbag/stock-market-game.git state-repo`; `git -C state-repo log --format='%h %ad %s' --date=iso -- state/engine.state.enc`.
3. **Önce drill** (`MARKET_SEED` ve `STATE_KEY` 6.1'deki gizli istemle, bitince `unset`):
   ```
   engine/.venv/Scripts/python -m market_engine fetch --out live-site
   git -C state-repo show <sha>:state/engine.state.enc > candidate.enc
   engine/.venv/Scripts/python -m market_engine drill --state candidate.enc --site live-site
   ```
   `ok: ... identical` görmeden aday durumu kullanma. Çıkış 5 ya da 3 ise bir önceki commit'i dene.
4. Seçilen sürümü geri koy: `git -C state-repo checkout <sha> -- state/engine.state.enc`, commit'le (`state: restore <sha>`), `git -C state-repo push origin HEAD:engine-state`.
5. `gh workflow run publish.yml --ref main`; yeşil + `check` çıkış 0.
6. Hiçbir commit sağlam değilse 9 (`genesis --force`).

Model geçişinden (15) önceki yedek de kullanılabilir (sürüm 2 durumlar dahil): `advance` pencereleri yeniden üretir ve geçişi aynı anda yapar.

`engine-state` dalı silindiyse ya da yoksa: `genesis.yml` dalı kendisi oluşturur ama yeni bir piyasa başlatır (`force` yoksa mevcut dosyayı ezmez); eski durum yerel bir kopyada ya da bir klonda varsa 4. adımdaki gibi dosyayı o klondan geri koy.

## 13. Düzenli kontrol listesi

- Her ay: Actions sekmesinde `Publish`, `Health`, `Restore drill` son çalışma tarihleri (10); drill yeşil mi (7).
- Her secret/anahtar değişikliğinden sonra: `fetch`, `check` ve bir `publish` çalışması.
- Her olaydan sonra: issue'ya neyin kırıldığı, ne yapıldığı ve bu sayfada eksik/yanlış bir şey varsa düzeltme (PR).

## 13.1 Piyasa günü sınırı değişirse (piyasa sıfırlama)

`config/game.json` > `market_day_start_utc_hour` (21 = Türkiye 00:00) günlük mumların ve fon NAV anının hizasını belirler. Değeri değiştirmek (ya da bu hizayı değiştiren bir motor sürümü yayımlamak) yayımlanmış günlük mumları ve `funds.json` anlarını tutarsız bırakır: yeni `genesis` (piyasa sıfırlama) gerekir. Değeri bu yüzden yalnızca oyuncu yokken değiştir. Adımlar 14. bölümdeki gibidir: `genesis.yml` (`confirm=GENESIS-FORCE`, `force=true`), sonra `check` ve `drill`.

**`genesis --force` son çaredir: her oyuncunun parasını sıfırlar.** Uygulama yeni piyasayı ilk günlük mumlardan tanır (kimliği alfabe sırasında en küçük üç şirket). Yeni veriyi indiren her telefonda:

- işlem kapanır ve "Piyasa yeniden başladı" penceresi çıkar; oyuncu "Başla" deyince 100.000 TL ile yeni defter açılır,
- hisseler, fonlar, bekleyen emirler ve hareketler gider; unvan, dersler ve görülen ders pencereleri kalır,
- eski defter telefonda `ledger-market-<n>` klasöründe saklanır, ama oyunda açılmaz ve uygulamadan geri alınamaz.

Önce 12'deki geri yüklemeyi dene. Çalıştırmadan önce kullanıcı onayı al ve oyunculara haber ver. Eski piyasanın yedeği sonradan bulunursa geri dönme: yeni piyasada başlayan oyuncuların parası bir kez daha sıfırlanır.

İlk günlük mumlar yayımlandıktan sonra hiç değişmemeli ve kırpılmamalıdır (`test_first_daily_candle_is_never_trimmed`); değişirse uygulama bunu sıfırlama sanar.

**Yeni piyasada, eskisinin izindeki üç şirketten en az birinin kimliği kalmalıdır** (bugünkü evrende kimliği alfabe sırasında en küçük üç şirket). Üçü birden kalkarsa uygulama sıfırlamayı fark etmez ve eski portföyü yeni piyasaya uygular.

Bilinen dar durum: sıfırlamadan hemen sonra telefondaki piyasa önbelleği bozulur ve CDN o an hâlâ eski yayını verirse, uygulama eski piyasayı geri gelmiş sanabilir; yeni yayın inince düzelir, ama yeni piyasada başlamış oyuncuya pencere yeniden çıkabilir.

## 14. İlk canlıya alma (go-live)

Sıra: secret'lar (6) -> config PR'ı `main`'e merge -> aşağıdaki adımlar.

1. **Beklenen gürültü:** merge ile ilk genesis arasında `health.yml` 404 nedeniyle bir `incident` issue'su açar, zamanlanmış `publish.yml` ise `engine-state` checkout'unda başarısız olur. İkisi de beklenir; genesis ve ilk yeşil publish sonrası `health` issue'yu kendisi kapatır. Bu yüzden genesis'i merge'den hemen sonra çalıştır.
2. **Genesis:** `gh workflow run genesis.yml --ref main -f launch=<sonraki 00/06/12/18 UTC, ISO Z> -f confirm=GENESIS`. `launch` geçmişte çok uzak olmasın: ilk publish lansmandan beri her pencereyi yeniden üretir ve 30 dakikalık zaman aşımı vardır. Genesis'i 00/06/12/18 saatlerinin `:17`'sinden uzakta başlat (9, adım 4) ve Actions'ta yeşil bittiğini doğrula.
3. **İlk publish:** `gh workflow run publish.yml --ref main`; yeşil bitince `engine/.venv/Scripts/python -m market_engine check` (çıkış 0, `ok: fresh`).
4. **Geri yükleme denemesi:** drill, `engine-state`'te en az bir ilerleten publish commit'i ister (gerçek zaman lansmanı geçince oluşur). Sonra: `gh workflow run restore-drill.yml --ref main -f commits_back=1`. Varsayılan 4 erken biter (`engine-state has fewer than 4 earlier commits.`); genesis'ten hemen sonra `HEAD~1` yalnız başlangıç (init) commit'idir.
5. **`engine-state` dalını koru:** force push ve silme kapalı olsun (repo ayarı; ayarı kullanıcı yapar). Normal commit'le geri yükleme (3.1, 12) bundan etkilenmez.
6. **Bilinen:** Pages `Cache-Control: max-age=600` gönderir, önbellek kırıcı yoktur; bir dağıtımdan sonraki ~10 dakika içinde `fetch` özet (hash) uyuşmazlığı görebilir. Yeniden çalıştır.
7. İlk indirme boyutunu (NFR-04) bu aşamada ölç ve `docs/gereksinimler.md`'ye yaz (2026-12-17: 815 KiB).

## 15. Model geçişi ve geri dönüş

Haber modeli, `engine/market_engine/news_v2.py` > `LIVE_SCHEDULE` satırındaki anda (`(sürüm, from_ms)`) değişir. Liste boşsa eski model sürer. Durum bir geçişi aşınca onu `news_models` alanına yazar; bundan sonra koddaki an değil, yazılı an geçerlidir.

**Kurallar**

- Yeni an, 6 saatlik pencere başında (00/06/12/18 UTC) ve birleştirmeden **en az 48 saat** sonra olur. Bu pay yayımlanmış geleceği korur; ikinci ve sonraki geçişler kendilerinden önceki 2 saatin fiyatını da değiştirebilir ve motor bunu her durumda yakalayamaz.
- **"Re-run" kullanma.** GitHub o çalışmanın eski commit'ini çalıştırır; geçişten sonrası eski modelle üretilir. Her zaman `gh workflow run publish.yml --ref main`.
- **Dondurulan girdiler.** Yayındaki bir modelin sabitleri, şablonlarının kimliği, yönü, sayısı ve sırası, söylentinin doğruluk oranı, bilanço takvimi ve sürpriz formülü, şirketler, `vol_class` ve sektör üyeliği değişmez (`text_tr` değişebilir). Ayar değişikliği yeni model sürümü ve yeni geçiş satırıdır; eski sürüm ve satırı kodda kalır.

**Geçişten sonra**

- `haber` ve `tuzak-soylenti` derslerini taşıyan uygulama sürümü oyunculara en erken geçiş anından **7 gün sonra** verilir. Eski modelin söylentileri 7 gün listede kalır ve sonuçları hiç gelmez; ders ise sonucun en geç bir günde geldiğini söyler. Geçiş ileri alınırsa bu tarih de kayar.

**Geri dönüş**

- Geçişten **12 saatten fazla** önce: satırı ileri al ya da sil (PR). İlk geçiş (2026-12-28 00.00 UTC) için son an 2026-12-27 12.00 UTC'dir. O andan sonraki ilk `publish` geçişi yayımlar ve duruma yazar; satırı değiştirmek artık işe yaramaz, geçiş olmuş say.
- Geçişten sonra: eski modele dönülmez; düzeltme yeni sürüm ve yeni geçiş anıyla yapılır.
- Durum sürüm 3'ü getiren PR geri alınmaz (`git revert`): eski kod bu durumu okuyamaz, yayın durur.

**Çıkış 3'ün iki nedeni** (ikisinde de hiçbir dosya yazılmamıştır)

- `the state is at ..., after the switch ..., but has no record of it`: durum geçişi eski modelle aşmış (eski commit yeniden çalıştırılmış) ya da an geçmişte seçilmiş.
- `the ... made again ... differ` (fiyat, mum, haber, bilanço, temettü ya da fon): yayın durumun önünde ve motor aynı veriyi üretmiyor. Eski commit dağıtım yapmış ama durumu kaydedilmemiştir, yeni geçiş yayımlanmış geleceğe denk gelmiştir ya da dondurulan bir girdi (bilanço, temettü ya da fon formülü dahil) değişmiştir.

**Kurtarma**

1. Durumun zamanını hata mesajından ya da `engine-state`'in son commit mesajından, yayının son anını 3.1, adım 1'deki komutla al.
2. Son birleştirmelerde dondurulan bir girdi değiştiyse o değişikliği geri al, 5. adıma geç.
3. Değilse ve `LIVE_SCHEDULE`'da durumun `news_models` alanında kayıtlı olmayan bir geçiş varsa, onun anını (`has no record of it` mesajında yazar; `differ` mesajında yazmaz, çizelgeden bak) bu iki zamandan da en az 48 saat ileri al (PR). Yayımlanmış fiyatlar aynı kalır, geçiş yeni anda olur.
4. Kayıtsız geçiş yoksa: durum dalına dokunma, `genesis --force` çalıştırma. Canlı yayını üreten commit'i `Publish` çalışmasından bul, ondan sonraki motor/Python/bağımlılık farkını PR ile geri al (durum sürüm 3'ü getiren PR hariç; o hiçbir zaman geri alınmaz). Olmazsa issue aç ve kullanıcıya sor.
5. `gh workflow run publish.yml --ref main`; yeşil + `check` çıkış 0, ardından drill (`commits_back=1`).

## 16. Mağazadaki uygulama sürümü bozuk

Belirti: uygulama açılmıyor, çöküyor, para yanlış ya da ilerleme kayboluyor. Kaynak: Play Console > Android vitals, oyuncu e-postası, yorumlar.

1. **Önce ayır.** "Veri güncel değil" bandı ya da eski fiyat varsa ve `check` yeşil değilse sorun yayın hattındadır: 3. `check` yeşilse sorun uygulamadadır.
2. **Durdur** (kullanıcı, Play Console): Releases > Manage rollout > Halt rollout. İlk sürüm durdurulamaz; o durumda ne yapılacağı [yayin.md](yayin.md) 9'daki tablodadır.
3. **Düzelt:** Play kimseyi eski sürüme döndürmez. Düzeltme daha yüksek `versionCode` ile çıkar. Defter şeması geri gidemez (`LedgerTooNew`).
4. **Doğrula:** düzeltilmiş sürümde aynı hata listede yeniden görünmez; dağıtım %10'dan başlar ve yayin.md 8'deki şartlarla ilerler. Bozuk olan ilk sürümse ya da oyuncular oynayamıyorsa düzeltme doğrudan %100 çıkar (yayin.md 9).

Piyasa yayınını uygulama hatası için durdurma: kurulu bütün sürümler aynı dosyaları okur.
