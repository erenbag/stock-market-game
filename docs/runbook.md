# İşletme el kitabı (runbook): yayın hattı

"Yayın durdu, ne yaparım?" sorusunun cevabı. Her olay: belirti, teşhis, düzeltme, doğrulama.
Bu sayfa var olan davranışı anlatır; kaynak: `.github/workflows/`, `scripts/incident.sh`, `engine/market_engine/` (`cli.py`, `fetch.py`, `health.py`, `drill.py`). Hattın tasarımı: [plan.md](plan.md) > Faz 3, [ADR-0003](adr/0003-encrypted-state-in-repo.md), [guvenlik.md](guvenlik.md).

Komutlar depo kökünden, Git Bash'te çalışır; Python için `engine/.venv/Scripts/python` kullanılır. Gizli değerleri (`MARKET_SEED`, `STATE_KEY`, `SIGNING_KEY`) sohbete, loga ya da issue'ya yapıştırma; yalnız kendi terminalinde, parola yöneticisinden ver.

## 1. Kısa harita

| Parça | Ne yapar |
| --- | --- |
| `publish.yml` | Her 6 saatte (`17 */6 * * *`) ve elle çalışır. Sıra (değişmez): `fetch` (canlı siteyi indir + doğrula) -> `advance` -> `verify` -> Pages'e dağıt -> durumu `engine-state` dalına commit'le (`state/engine.state.enc`). |
| `genesis.yml` | Yalnız elle; ilk piyasayı (ya da `force` ile yenisini) üretir. |
| `health.yml` | 2 saatte bir (`47 */2 * * *`): manifest imzalı ve en çok 8 saat eski mi (`check`). |
| `restore-drill.yml` | Ayda bir ve elle: yedeğin geri yüklenebildiğini kanıtlar (bkz. 7). |
| `incident` issue'su | Tek açık issue; hat bozulunca açılır ya da yorum alır (bkz. 2). |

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
| `fetch` adımı: `download failed`, `HTTP 5xx` | Pages erişilemiyor | 8 |
| `fetch` adımı: imza ya da özet hatası (`IntegrityError`) | Canlı dosyalar değişmiş ya da anahtar uyuşmuyor | 4 |
| `advance`: `behind the state file` | Yayın durumun gerisinde | 3.1 |
| `advance`: `MARKET_SEED does not match` | Tohum yanlış/kayıp | 5 |
| `advance`: durum çözülemiyor (GCM) | `STATE_KEY` yanlış/kayıp ya da durum bozuk | 5, 9 |
| `... environment variable ... missing or empty` (çıkış 2) | Secret tanımlı değil | 6 (secret'ı ekle), sonra yeniden çalıştır |
| Çalışma iptal (zaman aşımı) | Ağ/yarış | Yeniden çalıştır (3.2) |

Her düzeltmeden sonra doğrulama: `gh workflow run publish.yml --ref main`, çalışmanın yeşil bittiğini izle, sonra
`engine/.venv/Scripts/python -m market_engine check` (çıkış 0, `ok: fresh`).

### 3.1 Çıkış 3: yayın durumun gerisinde

Neden: `engine-state` canlı yayından ilerde (ör. canlı site eski bir sürüme döndü ya da dal elle ilerletildi). Normal akışta olmaz, çünkü durum yalnız dağıtımdan sonra commit'lenir.

1. Canlı yayının zamanını al:
   ```
   engine/.venv/Scripts/python -m market_engine fetch --out live-site
   python -c "import json; print(max(w['end_ms'] for w in json.load(open('live-site/manifest.json'))['windows']))"
   ```
2. `engine-state` geçmişinde, `state: advance to <zaman>` mesajı bu değerden **büyük olmayan** en yeni commit'i bul:
   `git clone --branch engine-state https://github.com/erenbag/stock-market-game.git state-repo`
   `git -C state-repo log --format='%h %ad %s' --date=iso -- state/engine.state.enc`
3. Aday durumu dene (gizli değerler kendi kabuğunda, `MARKET_SEED` ve `STATE_KEY`):
   `git -C state-repo show <sha>:state/engine.state.enc > candidate.enc`
   `engine/.venv/Scripts/python -m market_engine drill --state candidate.enc --site live-site` -> `ok: ... identical`.
4. Dalı o duruma döndür (geçmişi silmeden): `git -C state-repo checkout <sha> -- state/engine.state.enc`, commit'le (`state: restore <sha>`), sonra `git -C state-repo push origin HEAD:engine-state`. (`engine-state` korumasızdır; push senin kimliğinle yapılır.)
5. `publish.yml`'i elle çalıştır (yukarıdaki doğrulama). Yayın ileri sarılır, motor eksik pencereleri aynı değerlerle yeniden üretir.

Sorun sürerse 9'a bak; sonucu issue'ya yaz.

### 3.2 Zaman aşımı ya da yarım kalan çalışma

Durum yalnız dağıtım başarılıysa commit'lenir; çalışma yarıda kalırsa yayın durumun önünde ya da eşit kalır, bu güvenlidir. Çalışmayı yeniden çalıştırmak yeterlidir. Çalışma *iki ardışık çalışmanın çakışması* nedeniyle (bir çalışma dağıtım yaparken ötekinin `fetch`'i) çıkış 3 verirse de aynı şekilde yeniden çalıştır.

## 4. İmza hatası

Belirti: `fetch`, `verify` ya da `check` çıkış 3, mesajda imza ya da özet; `Health` kırmızı.

Teşhis:
- `curl -s https://erenbag.github.io/stock-market-game/manifest.json | head -c 300` ve `.../manifest.sig`: dosyalar var mı, imza base64 mi?
- `engine/.venv/Scripts/python -m market_engine fetch --out live-site` hangi dosyada (özet/imza) kırılıyor?
- `config/game.json` > `data_public_key` gerçek açık anahtar mı (başlangıçta yer tutucu `AAAA...` olabilir) ve `SIGNING_KEY` secret'ının eşi mi?

Düzeltme:
- Secret ya da config yanlışlıkla değiştiyse: doğru çifti geri koy (parola yöneticindeki kopya). Config'i değiştirdiysen `engine/.venv/Scripts/python scripts/sync_config.py` çalıştır, PR ile birleştir.
- Sorun yalnız canlı dosyalardaysa (değiştirilmiş ya da yarım dağıtım): `publish` önce canlı siteyi doğrular ve geçemezse durur; bozuk canlı siteyi atlayıp yeniden yayınlayan bir komut **yoktur**. `engine-state`'in sağlam olduğunu 12. adım 3'teki `drill`'le doğrula, issue aç (`area:pipeline`, `prio:high`), kullanıcıya haber ver. Tek var olan yol `genesis --force`'tur (piyasa sıfırlanır, bkz. 9); kullanıcı onayı şart.
- Anahtar gerçekten döndürülecekse 8.

Doğrulama: `fetch` ve `check` çıkış 0.

## 5. Tohum (`MARKET_SEED`) uyuşmuyor ya da kayıp

`MARKET_SEED` lansmandan sonra **asla** değişmez (durum, tohumun parmak izini taşır). Yanlış girildiyse parola yöneticisindeki değeri geri koy. Kayıpsa: bkz. 9.

## 6. Secret'lar

- Üç secret (`MARKET_SEED`, `STATE_KEY`, `SIGNING_KEY`) `github-pages` **environment** secret'ıdır (yalnız `main` kullanabilir). `pull_request` olaylarında secret yoktur.
- Üretim (kendi terminalinde): `engine/.venv/Scripts/python scripts/new_secrets.py` değerleri yazdırır; her birini parola yöneticisine kaydet.
- Yükleme: değeri stdin'den ver, komut satırına yazma:
  `gh secret set STATE_KEY --env github-pages` (komut değeri ister; aynısı `MARKET_SEED` ve `SIGNING_KEY` için).
- Açık anahtar (gizli değil) `config/game.json` > `data_public_key` alanına girer, ardından `engine/.venv/Scripts/python scripts/sync_config.py`; PR ile `main`'e.
- Sohbete, loga, issue'ya yapıştırma. Sızdığını düşünürsen ilgili bölüme (8 ya da 9) geç.

## 7. Geri yükleme denemesi (restore drill)

Yedek, `engine-state` dalının commit geçmişidir. `restore-drill.yml` ayda bir (`29 5 3 * *`) ve elle (`commits_back`, 1-200, varsayılan 4 = yaklaşık bir gün) çalışır: N commit önceki durumdan canlı sitenin tick pencerelerini yeniden üretir ve dosyaları **bayt bayt** karşılaştırır; son durumun (HEAD) tarihe kadar yeniden üretildiğini de doğrular. Yalnız okur: imzalamaz, dağıtmaz, commit'lemez.

- Çıkış 5: eşleşme yok, yedek güvenilmez; issue aç (`area:pipeline`, `prio:high`) ve nedenini bulmadan durum dalına dokunma.
- Çıkış 3 sahte alarm olabilir: `fetch` sırasında bir `publish` dağıtım yaptıysa durum/yayın uyuşmaz; yeniden çalıştır.
- `HEAD~N` geçmişte bir `genesis --force` yeniden tohumlamasını aşıyorsa mesaj yanıltıcı (seed mismatch, çıkış 3) olur; daha küçük `commits_back` dene.
- Her drill çalışması `github-pages` ortamında bir dağıtım kaydı bırakır; beklenen davranıştır.
- Elle deneme: `gh workflow run restore-drill.yml --ref main -f commits_back=4`.

## 8. `SIGNING_KEY` sızdı ya da döndürülecek

Etki: saldırgan sahte ama geçerli imzalı dosya yayınlayabilir (yayın için ayrıca Pages dağıtım yetkisi gerekir). Uygulama açık anahtarı gömülü taşır (pin), bu yüzden anahtar değişince **yeni uygulama sürümü şarttır**; eski uygulamalar yeni dosyaları reddeder.

Adımlar:
1. Yeni anahtar çifti üret (`scripts/new_secrets.py`; yalnız imza anahtarını al), parola yöneticisine kaydet.
2. `config/game.json` > `data_public_key`'i yeni açık anahtarla değiştir, `sync_config.py` çalıştır, uygulama sürümü hazırla (anahtar uygulamada sabit).
3. `gh secret set SIGNING_KEY --env github-pages` ile yeni gizli anahtarı yükle.
4. Bilinen sınır ([#63](https://github.com/erenbag/stock-market-game/issues/63)): `publish.yml`, canlı siteyi `config`'teki açık anahtarla doğrular; canlı site hâlâ eski anahtarla imzalı olduğundan ilk yayın çıkış 3 ile durur (`health` ve `drill` de). Var olan komutlarla tek yollar: (a) geçici bir PR'la `fetch` adımına `--public-key <ESKI_ANAHTAR>` ekleyip bir çalışma yapmak, sonra PR'ı geri almak (bu, `test_workflows.py`'deki "`--public-key` yok" kuralını da geçici değiştirir); ya da (b) `genesis --force` (piyasa sıfırlanır, bkz. 9). Kalıcı çözüm #63.
5. Doğrulama: `fetch` ve `check` çıkış 0; uygulama sürümü yayında.

`STATE_KEY` döndürme: **henüz desteklenmiyor**. Durumu yeni anahtarla yeniden şifreleyen komut yok ([#62](https://github.com/erenbag/stock-market-game/issues/62)). Anahtar sızarsa tek var olan yol `genesis --force` (yeni piyasa). Not: repo açık olduğundan eski `engine-state` commit'leri eski anahtarla her zaman açılabilir kalır; geçmiş durumlar zaten gelecek fiyatlar için kullanışlıdır (bkz. ADR-0003).

## 9. Kayıp secret

| Kayıp | Sonuç | Çare |
| --- | --- | --- |
| `STATE_KEY` | Durum okunamaz (çıkış 3); kurtarılamaz | `genesis --force`: yeni piyasa |
| `MARKET_SEED` | Parmak izi uyuşmaz; kurtarılamaz | `genesis --force`: yeni piyasa |
| `SIGNING_KEY` | Yayın imzalanamaz | Yeni anahtar, bkz. 8 (veri/durum etkilenmez) |

`genesis --force` piyasayı **sıfırlar**: eski fiyat geçmişi ve oyuncuların konumları anlamını yitirir. Yalnız son çare olarak ve kullanıcı onayıyla:
1. Önce parola yöneticisini ve eski cihaz kopyalarını ara; secret'lar bir kez kaybolunca kurtarılamaz.
2. Yeni değerleri üret (6) ve yükle.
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
3. **Önce drill** (kendi kabuğunda, `MARKET_SEED` ve `STATE_KEY` ile):
   ```
   engine/.venv/Scripts/python -m market_engine fetch --out live-site
   git -C state-repo show <sha>:state/engine.state.enc > candidate.enc
   engine/.venv/Scripts/python -m market_engine drill --state candidate.enc --site live-site
   ```
   `ok: ... identical` görmeden aday durumu kullanma. Çıkış 5 ya da 3 ise bir önceki commit'i dene.
4. Seçilen sürümü geri koy: `git -C state-repo checkout <sha> -- state/engine.state.enc`, commit'le (`state: restore <sha>`), `git -C state-repo push origin HEAD:engine-state`.
5. `gh workflow run publish.yml --ref main`; yeşil + `check` çıkış 0.
6. Hiçbir commit sağlam değilse 9 (`genesis --force`).

`engine-state` dalı silindiyse ya da yoksa: `genesis.yml` dalı kendisi oluşturur ama yeni bir piyasa başlatır (`force` yoksa mevcut dosyayı ezmez); eski durum yerel bir kopyada ya da bir klonda varsa 4. adımdaki gibi dosyayı o klondan geri koy.

## 13. Düzenli kontrol listesi

- Her ay: Actions sekmesinde `Publish`, `Health`, `Restore drill` son çalışma tarihleri (10); drill yeşil mi (7).
- Her secret/anahtar değişikliğinden sonra: `fetch`, `check` ve bir `publish` çalışması.
- Her olaydan sonra: issue'ya neyin kırıldığı, ne yapıldığı ve bu sayfada eksik/yanlış bir şey varsa düzeltme (PR).
