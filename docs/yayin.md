# Mağaza yayını: metinler, formlar, dağıtım, geri alma

"Uygulamayı Google Play'e nasıl koyarım, bozuk çıkarsa ne yaparım?" sorusunun cevabı. Bölümler sırayla yapılır.

- **Sen:** proje sahibi. Hesap, para, kimlik, parola, form gönderme ve yayın düğmesi yalnız sendedir.
- **Ajan:** Claude. Kod, metin taslağı ve ölçüm hazırlar. Parola, anahtar ve kimlik bilgisi istemez; bunları sohbete yazma.

Komutlar Windows PowerShell içindir ve `C:\dev\borsa-oyunu` klasöründen çalışır. Play Console İngilizce menü adlarıyla yazıldı; ekranda yeri değişmiş olabilir.
Play kuralları 2026-12-25'te bakıldı ([Kaynaklar](#kaynaklar)). Bu tarihten çok sonra okuyorsan önce onlara yeniden bak.

## 1. Tarihler ve kapılar

| Adım | En erken | Önce tamam olmalı |
| --- | --- | --- |
| Play hesabı, anahtar, formlar | Şimdi | - |
| İç test, **yalnız senin telefonunda** | Şimdi | Bölüm 2-4 |
| Kapalı test | **4 Ocak 2027, 03.00** (Türkiye) | Bölüm 7'deki kapalı test kapısı |
| Üretim başvurusu | 18 Ocak 2027 | En az 12 testçi, 14 gün kesintisiz |
| Mağaza | Google onayından sonra, 25 Ocak civarı | Mağaza kapısı (8) |

- **4 Ocak kuralı:** hiçbir oyuncu ve testçi uygulamayı bu tarihten önce almaz. Tarih, haber modelinin 28 Aralık 03.00'teki geçişinden 7 gün sonradır. Geçiş kayarsa bu tarih de aynı kadar kayar ([runbook](runbook.md) 15).
- Tarihler "en erken"dir. Kimlik doğrulama ve Google incelemesi günler sürebilir.

## 2. Play hesabı

**Sen:**

- [ ] Mağazada görünecek ayrı bir e-posta adresi aç. Kişisel adresini kullanma.
- [ ] [Play Console](https://play.google.com/console/signup)'da **kişisel** hesap aç. 25 doları öde (bir kez; ön ödemeli kart geçmez), kimliğini ve Android telefonunu doğrula.
- [ ] Bil: yasal adın, ülken ve bu e-posta adresi mağazada herkese görünür.
- [ ] Hesapta iki adımlı doğrulamayı aç.
- [ ] Gizlilik metnini oku (`web/gizlilik.html`), onayla ve bir uzmana sor. Bu metin hukuki görüş değildir.
- [ ] Ajana üç şey söyle: veri sorumlusu olarak yazılacak **ad**, e-posta adresi, metnin geçerlilik tarihi. Bil: ad ve adres **herkese görünür olur**: GitHub'daki depoda (geçmişi silinmez), web sayfasında ve uygulamada.
- [ ] Metin senin adına iki söz verir, ikisini de elle sen tutarsın: gelen isteğe **30 gün** içinde yanıt ver; konu kapanınca iletiyi posta kutusundan ve çöp kutusundan sil. Posta kutusuna haftada bir bak.
- [ ] **Create app** ile uygulamayı oluştur: dil Türkçe, **Game**, **Free**, iletişim e-postası (yukarıdaki adres), paket adı `io.github.erenbag.stockgame`. Paket adı sonradan değişmez. Ücretsiz çıkan uygulama sonradan ücretli yapılamaz.
- [ ] Aynı ekrandaki üç beyanı oku ve kabul et: Play geliştirici politikaları, ABD ihracat yasaları, Play App Signing şartları. Ajan senin yerine kabul etmez.

**Ajan:** üçünü `config/game.json` > `privacy_controller`, `privacy_contact` ve `privacy_date` (`2027-01-04` biçimi) alanlarına yazar, `scripts/sync_config.py` çalıştırır, PR açar. Biri bile boşken web sayfası yayımlanmaz, uygulamada o satırda "Yayından önce doldurulacak" yazar. PR birleştikten sonraki ilk `Publish` çalışması sayfayı yayımlar; ajan sayfanın açıldığını denetler.

## 3. Yükleme anahtarı

**Sen,** bir kez. Anahtar, yüklediğin paketin senden geldiğini kanıtlar. Oyuncuya giden paketi Google kendi sakladığı anahtarla imzalar (Play App Signing).

1. Parola yöneticinde uzun bir parola üret. Yalnız İngilizce harf ve rakam kullan. Parolayı hiçbir komutun içine yazma.
2. Anahtarı depo dışında üret. `keytool` parolayı iki kez sorar; o zaman yaz. Yazarken ekranda bir şey görünmez.

   ```powershell
   $klasor = "$HOME\oyun-anahtari"
   New-Item -ItemType Directory -Path $klasor
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -keystore "$klasor\upload.jks" -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=upload"
   ```

3. Ayar dosyasını aç, "yeni dosya oluşturulsun mu" sorusuna Evet de:

   ```powershell
   notepad "$HOME\oyun-anahtari\upload.properties"
   ```

   Şu dört satırı yaz, iki parola yerine de aynı parolayı koy ve kaydet:

   ```properties
   storeFile=upload.jks
   storePassword=PAROLAN
   keyAlias=upload
   keyPassword=PAROLAN
   ```

4. İki yedek al: `upload.jks` dosyasını bir USB belleğe **ve** ikinci bir yere (parola yöneticisinin dosya eki ya da başka bir disk) kopyala. Parola, parola yöneticisinde ve kâğıtta dursun; USB belleğe yazma.
5. **İki yedeği de** denetle. İkinci yedek parola yöneticisindeyse dosyayı oradan geri indir. `E:` yerine belleğin harfini, son yola ikinci yedeğin yerini yaz. Üç `Hash` de aynı olmalıdır:

   ```powershell
   Get-FileHash "$HOME\oyun-anahtari\upload.jks", "E:\upload.jks", "$HOME\Downloads\upload.jks"
   ```

   Denetim için indirdiğin kopyayı sonra sil.

- [ ] Anahtar üretildi; iki yedeğin `Hash` değeri de aslıyla aynı.

**Anahtar ya da parola kaybolur veya çalınırsa** (hepsi sen). Oyuncular etkilenmez.

1. Parola yöneticinde **yeni bir parola** üret. Eskisini kullanma; anahtarı alan kişi onu da biliyor olabilir.
2. 2. adımdaki `keytool` komutunu yeniden çalıştır: dosya adını `upload2.jks` yap, `New-Item` satırını atla, yeni parolayı yaz.
3. Sertifikayı dışa aktar:

   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -exportcert -rfc -alias upload -keystore "$HOME\oyun-anahtari\upload2.jks" -file "$HOME\oyun-anahtari\upload2.pem"
   ```

4. Play app signing sayfasını aç (yolu: 4. bölüm, 6. adım). **Request upload key reset** de, nedeni yaz, `upload2.pem` dosyasını yükle. Anahtar **çalındıysa** bunu hemen yap.
5. `upload.properties` içinde üç satırı değiştir: `storeFile=upload2.jks` ve **iki parola satırı** (`storePassword`, `keyPassword`).
6. `upload2.jks` için iki yedeği ve denetimi baştan yap (4. ve 5. adım). Yeni anahtar Play'de geçerli olunca eski yedekleri sil.

## 4. Paketi derle ve yükle

Her sürümde aynıdır.

1. **Ajan:** PR ile `app/pubspec.yaml` sürümünü yükseltir. `+` işaretinden sonraki sayı (`versionCode`) her yüklemede artar. Yüklenen bir sayı, iç testte bile, bir daha kullanılamaz.
2. **Sen:** PR birleşince güncel `main`'i al. İkinci komut hiçbir şey yazmamalıdır; yazarsa dur ve ajana sor.

   ```powershell
   git switch main
   git status --short
   git pull --ff-only
   ```

3. **Sen:** anahtarın yerini söyle ve derle. İlk satır yalnız açık olan pencerede geçerlidir.

   ```powershell
   $env:STOCKGAME_KEY_PROPERTIES = "$HOME\oyun-anahtari\upload.properties"
   Push-Location app
   C:\dev\flutter\bin\flutter.bat build appbundle --release
   Pop-Location
   ```

4. **Sen:** gizlilik metnini ve paketi denetle.

   ```powershell
   py -3.12 scripts\privacy_page.py --release
   $LASTEXITCODE
   py -3.12 scripts\check_release.py app\build\app\outputs\bundle\release\app-release.aab
   $LASTEXITCODE
   ```

   Sonra `https://erenbag.github.io/stock-market-game/gizlilik.html` adresini tarayıcıda aç. Sayfa her yayında yeniden kopyalanır; kopya başarısız olursa kimseye haber gitmeden kaybolur.

   İki çıkış da `0` ise ve sayfa açılıyorsa yükle. Değilse **yükleme**; yazılan nedeni ajana ver. Tek istisna: yalnız senin olduğun iç testte gizlilik denetimi `1` verebilir ve sayfa henüz olmayabilir. Ayrıntı: [guvenlik.md](guvenlik.md#yükleme-anahtarı).
5. **Sen:** Play Console'da ilgili testi ya da **Production**'ı aç, **Create new release** de ve `.aab` dosyasını yükle. İlk yüklemede Google'ın ürettiği imza anahtarını (varsayılan) kabul et.
6. **Sen:** ilk yüklemeden sonra Play app signing sayfasını aç: **Protected with Play > Play Store distribution > Go to Play app signing > Play Store protection > Manage Play app signing**. **Upload key certificate** altındaki SHA-256'yı 4. adımda yazılanla karşılaştır. Aynı olmalıdır.
7. **Ajan** sürüm notunu `CHANGELOG.md`'den yazar (Türkçe, en çok 500 karakter). **Sen** yapıştırır ve gönderirsin.

## 5. Mağaza metni ve formlar

### Mağaza metni

Metinler aşağıdaki üç kutudan **olduğu gibi** kopyalanır. `scripts/tests/test_store_texts.py` uzunlukları, yasak sözleri ve adı denetler.

**Oyunun adı yalnız bu kutuda durur** ve `config/game.json` > `game_name` ile aynıdır. Şimdiki ad geçicidir (#19). Ad değişince ikisi birlikte değişir; açıklamalara ad yazılmaz.

```text ad
borsa-oyunu
```

Kısa açıklama (en çok 80 karakter):

```text kisa-aciklama
Kurgusal borsada oyun parasıyla al, sat ve öğren. Gerçek para yok.
```

Uzun açıklama (en çok 4.000 karakter):

```text uzun-aciklama
Kurgusal şirketlerin hisselerini oyun parasıyla alıp sattığın bir borsa öğrenme oyunu. Gerçek para yok, gerçek şirket yok, gerçek fiyat yok. Oyundaki hiçbir bilgi yatırım tavsiyesi değildir.

Borsayı hiç bilmiyorsan buradan başlayabilirsin. 100.000 TL oyun parasıyla başlarsın. Fiyatlar 10 saniyede bir yenilenir ve piyasa her gün, günün her saati açıktır.

NELER VAR?
• İlk açılışta kısa bir tur: ilk hisseni sen seçer ve alırsın. İstersen turu geçersin.
• 5 sektörde 20 kurgusal şirket ve 7 yatırım fonu
• Hisse alma ve satma, binde 1 komisyon, zarar kes emri, temettü
• Şirket ve sektör haberleri. Söylentilerin hepsi doğru çıkmaz.
• Portföyünün değeri, dağılımı ve son hareketlerin
• Geri döndüğünde "Sen yokken" özeti: çalışan emirlerin, temettülerin ve portföyünün değerindeki değişim
• Çizgi ve mum grafikleri, hareketli ortalama, RSI, F/K ve PD/DD

OYNARKEN ÖĞREN
• Örnekli ve mini görevli 17 kısa ders: komisyon, çeşitlendirme, fon riski, haber, sık düşülen tuzaklar ve daha fazlası
• Oyunun gerçek hayattan ayrıldığı yerler derslerde ayrıca yazar.
• Üç seviye: Stajyer, Yatırımcı, Uzman. Dersleri bitirip portföyünü dengeli büyüttükçe yeni araçlar açılır.
• Paranın büyük kısmını tek hisseye koyarken oyun seni uyarır, ama karar senindir.

BİLMEN GEREKENLER
• Hesap açman gerekmez. Reklam ve uygulama içi satın alma yoktur.
• İlerlemen yalnız telefonunda durur. Uygulamayı silersen ya da telefon değiştirirsen ilerlemen gider.
• İlk açılışta internet gerekir. Sonra internet kesilirse, inmiş veri bitene kadar oynayabilirsin.
• 13 yaş ve üstü içindir. Dili Türkçedir.

Oyundaki sonuçlar gerçek yatırımda ne olacağını göstermez.
```

- **Yazılmayan sözler:** "kazan…", "gerçek borsa", "sinyal", gerçek şirket adı, sıralama ("en iyi") ve fiyat sözü ("ücretsiz").
- **Henüz yazılmayan özellik:** büyüyen ofis (iki görsel pakete girince). Tur ve "Sen yokken" özeti 0.5.0 sürümünde vardır ve metindedir. Metin yalnız yüklenen pakette olanı anlatır.
- **Store settings:** Game, kategori **Simulation**. İletişim: 2. bölümdeki e-posta. Ülke (**Production > Countries / regions**): yalnız Türkiye. Dil: yalnız Türkçe.
- **Görseller:** ajan hazırlar, sen onaylar ve yüklersin. Kapalı testten önce gerekir (7). Simge 512×512 PNG; tanıtım görseli 1024×500; telefon ekran görüntüsü: Play en az 2 ister, hedefimiz 4 (1080×1920). Görüntüler yüklenen paketteki ekranlardır. Görsel yapay zekâyla yapıldıysa Play'in o görsel için gösterdiği kutuyu işaretle.

### Form yanıtları

**Sen** doldurur ve gönderirsin: **Policy and programs > App content**. Formlar kapalı testten önce biter; veri güvenliği formundan yalnız iç test muaftır. Yanıtlar 0.5.0 sürümünün koduna göredir (2026-12-28'de yeniden okundu). Ekrandaki soru tabloda yoksa ya da farklıysa tahmin etme, ajana sor.

| Form | Yanıt | Gerekçe |
| --- | --- | --- |
| Privacy policy | `https://erenbag.github.io/stock-market-game/gizlilik.html` | Sayfa yayımlanmadan yazma; önce tarayıcıda aç |
| Ads | Hayır | Reklam ve reklam paketi yok (`pubspec.yaml`) |
| Advertising ID | Hayır | `AD_ID` izni yok; `check_release.py` her pakette bakar |
| Sign-in details (App access) | Her şey kısıtlamasız açık | Giriş ekranı yok. Seviyeyle açılan araçlar oyunun ilerlemesidir, erişim kısıtı değildir |
| Data safety | Veri toplanmıyor ve paylaşılmıyor | Aşağıda |
| Financial features | **My app doesn't provide any financial features** | Alım satım oyun parasıyla, kurgusal şirketlerdedir. Gerçek emir, ödeme, cüzdan ya da kişisel öneri yok. "Stock trading and portfolio management" işaretlenmez |
| Target audience | **13-15, 16-17, 18 and over** | Dersler 13 yaş ve üstü için. 13 altı seçilirse Aile politikası gelir |
| Mağaza sayfası çocukları çeker mi? | Hayır | Çocuk karakter ve oyuncak yok. Görseller seçilince yeniden bak |
| Health apps | Sağlık özelliği yok | Sağlık yalnız kurgusal bir sektörün adıdır. Form herkese zorunludur |
| Government apps | Hayır | Devlet kurumu adına değil |
| News | Haber uygulaması değil | Haberler kurgusaldır ve oyunun parçasıdır |

**Google finans uygulaması sayarsa** ya da kuruluş hesabı isterse yanıtı değiştirip yeniden deneme. Dur, iletiyi ajana göster, birlikte karar verin (faz planı, risk P1).

**Data safety, neden "hayır"?** Google "toplamak" sözüyle verinin telefondan dışarı gönderilmesini anlatır.

- Uygulama yalnız piyasa dosyalarını indirir (`market_repository.dart`): tek adrese, HTTPS ile. İstekte yalnız `stockgame/<sürüm>` yazar; kimlik, bakiye ya da işlem gitmez.
- Oyun kaydı, uygulamadan ayrıldığın an ve rastgele kurulum numarası telefondan çıkmaz. Android yedeği kapalıdır.
- Çökme bilgisini uygulama göndermez. Onu, telefonunda izin veren kullanıcılardan Google Play toplar.
- **Yorum payı:** her indirmede olduğu gibi GitHub, IP adresini görür ve güvenlik için kaydeder. Biz bu kayda erişemeyiz ve IP'yi kullanmayız; bu yüzden yanıt "hayır"dır. Google'ın metni tam bu durumu yazmaz. Gizlilik sayfası bunu açıkça söyler.

**IARC anketi (Content ratings).** Kategori **Game**, e-posta 2. bölümdeki adres. Google soruları önceden yayımlamaz; konuya göre yanıtlar:

| Konu | Yanıt | Gerekçe |
| --- | --- | --- |
| Şiddet, kan, korku | Yok | Bir haber metni "fabrikasında yangın çıktı" der; görüntü ve yaralanma yok |
| Cinsellik, küfür, nefret söylemi | Yok | Metinlerin hepsi hazırdır |
| Alkol, tütün, uyuşturucu | Yok | Kurgusal bir ilaç ve bir içecek şirketinin adı geçer; kullanım yok |
| Gerçek parayla kumar | Yok | Gerçek para, ödül ve paraya çevirme yok |
| Kumar benzetimi | Yok | Kumarhane, bahis, çekiliş yok. Soru "oyun parasıyla borsa" diye sorarsa evet de |
| Şans kutusu, rastgele ödül | Yok | Satın alınan ya da açılan rastgele öğe yok |
| Dijital satın alma | Yok | Ödeme paketi yok |
| Kullanıcılar arası iletişim, içerik paylaşımı | Yok | Tek kişilik; yazı ya da resim gönderilmez |
| Konum ya da kişisel bilgi paylaşımı | Yok | Bu izinler ve alanlar yok |
| Sınırsız internet, tarayıcı | Yok | Uygulama web sayfası açmaz |

**Yanıtlar ne zaman yeniden okunur?** Yeni izin, paket, ağ adresi, hesap, reklam, satın alma, bildirim ya da oyuncular arası özellik gelince. Hesaplı sürüm (Bölüm C) veri güvenliği yanıtını, uzun açıklamayı ve gizlilik sayfasını kesin değiştirir.

## 6. İç test (yalnız senin telefonun)

- [ ] **Sen:** 4. bölümü uygula, paketi **Internal testing**'e yükle. Testçi listesinde yalnız kendi adresin olsun.
- [ ] **Sen:** telefonu USB ile bağla. Üzerindeki deneme sürümünü sil; imzası farklıdır, üstüne kurulmaz. **O telefondaki deneme ilerlemesi gider.**

  ```powershell
  & "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" uninstall io.github.erenbag.stockgame
  ```

- [ ] **Sen:** katılım bağlantısını telefonda aç, uygulamayı Play'den kur. Uygulama açılır ve fiyat değişir.
- [ ] **Ajan:** telefonda ölçer ve [gereksinimler.md](gereksinimler.md)'ye yazar: monitöre geçiş (NFR-01, ≤ 500 ms), açılış (NFR-02, ortanca ≤ 3.000 ms), indirme boyutu, 00.00'da fon emri, TalkBack.
- [ ] **Sen ve ajan:** daha yüksek `versionCode` ile ikinci bir paket yükleyin. Güncelleme sonrası nakit, hisse, zarar kes ve bekleyen fon emri aynı kalır.
- [ ] **Sen ve ajan:** 1-5. bölümleri ekranda gördüğünüzle karşılaştırın. Ajan farkları bu dosyaya yazar. #56 bundan sonra kapanır.

## 7. Kapalı test

Kişisel hesapta mağaza ancak bundan sonra açılır: başvuru anında en az **12** testçi, son **14 gün** kesintisiz katılmış olmalıdır. Hedef 16 davet. Ayrılıp dönen testçinin günleri baştan sayılır.

**Kapalı test kapısı.** Play, uygulama kurulumu bitmeden (**Complete app setup**) kapalı testi açmaz. Paketi göndermeden önce hepsi işaretli olmalıdır:

- [ ] İç test listesi (6) bitti.
- [ ] **Ajan hazırlar, sen onaylar ve girersin:** mağaza sayfası (**Store listing**) dolu: ad, kısa ve uzun açıklama, simge, 1024×500 tanıtım görseli, ekran görüntüleri (5). Paketteki simge de aynıdır.
- [ ] **Sen:** 5. bölümdeki formların hepsi gönderildi; gizlilik sayfası tarayıcıda açılıyor.
- [ ] **Sen:** Play Console > **Dashboard**'da kurulum adımlarında eksik kalmadı.
- [ ] 4 Ocak 2027, 03.00 geçti. **Ajan** doğruladı: runbook 15'teki geçiş 28 Aralık'ta oldu.

Kapalı test için **gerekmeyenler:** küçük ve büyük ofis görselleri ile oyunun kesin adı. Geçici ad kullanılabilir. İkisi yalnız mağaza kapısındadır (8).

**Adımlar:**

- [ ] **Sen:** testçileri bul. 18 yaş altı için velisiyle konuş. Adresleri yalnız Play Console'daki listeye yaz; depoya ve sohbete yazma.
- [ ] **Sen:** iç teste katılan kapalı testi alamaz. Önce **kendi telefonunu** geçir: iç testten katılım sayfasında ayrıl, adresini iç test listesinden sil, kapalı test listesine ekle ve kapalı testin bağlantısından katıl. Testçileri iç test listesine hiç ekleme.
- [ ] **Sen:** paketi **4 Ocak 2027, 03.00'ten önce gönderme**: inceleme bitince sürüm kendiliğinden açılır.
- [ ] **Sen:** **Closed testing** ülkesi Türkiye; geri bildirim adresi 2. bölümdeki e-posta. Paketi yükle, bağlantıyı testçilere kendin gönder. Mesaja aşağıdaki kutuyu ekle. Play bu hataları bize göstermez.

  ```text testci-mesaji
  Uygulama açılmazsa, paran yanlışsa ya da "Hesap kaydına ulaşılamıyor" veya "Hesap kaydın bozulmuş, açılamıyor" yazısını görürsen ekran görüntüsüyle bu adrese yaz. "Yeniden başla"ya dokunmadan önce ekran görüntüsü al. Uygulamayı silme.
  ```

- [ ] **Ajan:** 1., 7. ve 14. günde kaydeder: testçi sayısı, çökme, geri bildirim özeti. Ad ve e-posta yazmaz; sayıları sen söylersin.
- [ ] **Sen ve ajan:** durdurma denemesi. İkinci sürümü %50 ile aç, 9. bölümdeki gibi durdur, sonra sürdür ve %100 yap. Durduğunu Play Console'da görürsün. Güncelleme %50'de senin telefonuna gelmeyebilir; %100'den sonra **senin telefonunda** (artık kapalı testte) kur: nakit, hisse ve emirler aynı kalmalıdır.
- [ ] **Sen:** test bitince ve üretim onayı gelince testçi listesini sil.

## 8. Mağaza ve aşamalı dağıtım

**Mağaza kapısı.** Hepsi işaretlenmeden **Production**'a gönderilmez:

- [ ] Google üretim erişimini onayladı (başvuru taslağını ajan yazar, sen gönderirsin).
- [ ] 4 Ocak 2027 geçti; açık kritik hata yok.
- [ ] Oyunun adı seçildi (#19) ve mağaza metninde.
- [ ] Küçük ve büyük ofis görselleri pakette.
- [ ] NFR-01 ve NFR-02 telefonda ölçüldü ve geçti.
- [ ] Gizlilik sayfası açılıyor; 5. bölümdeki metin ve yanıtlar bu paketle aynı.
- [ ] Piyasa yayını sağlıklı: GitHub Actions > `Health` yeşil.
- [ ] Play politika duyurularına ve 5651 alt düzenlemesine yeniden bakıldı. Tarih: ________

**İlk sürüm.** Play, ilk üretim sürümünde yüzde seçtirmez. Sınır, ülkedir: yalnız Türkiye. İlk sürüm durdurulamaz da; bu yüzden asıl eleme kapalı testtir. İlk 2 gün her gün aşağıdaki şartlara bak.

**Sonraki sürümler.** %10 → %50 → %100. Her basamak **en az 2 gün** sürer. Defter şemasını değiştiren sürüm %10'da **en az 7 gün** bekler. Yüzde kendiliğinden artmaz: **Releases > Manage rollout > Update rollout** (sen).

| İlerleme şartı | Nereden bakılır |
| --- | --- |
| Yeni kritik hata yok (açılmıyor, para yanlış, ilerleme kayboldu) | E-posta, mağaza yorumları, `bug` issue'ları |
| Çökmesiz kullanım ≥ %99, yani **User-perceived crash rate** ≤ %1 | **Android vitals > Overview**, bu sürüm için |
| **User-perceived ANR rate** (donma) ≤ %0,47 | Aynı yer |
| Yeni defter hatası yok ("Hesap kaydına ulaşılamıyor" ya da "Hesap kaydın bozulmuş, açılamıyor" iletisi) | Yalnız e-posta ve yorumlar; Play bunu **göstermez**. Sürüm notunun sonuna eklenir: "Hesap kaydınla ilgili bir hata yazısı görürsen uygulamayı silme, bize e-posta yaz. "Yeniden başla"ya dokunmadan önce ekran görüntüsü al." |

- Play oturum değil, gün başına etkilenen kullanıcı sayar. Az kullanıcı varken oran hiç görünmez. Boş ekran "sorun yok" demek değildir: **Crashes and ANRs** listesine ve e-postaya bak, basamağı 2 gün daha uzat.
- Bir şart tutmazsa ilerleme; 9. bölüme geç.

## 9. Bozuk sürüm: durdur ve düzelt

Play kimsenin telefonunu eski sürüme döndürmez. Sıra: **durdur → düzelt → daha yüksek `versionCode` ile yayımla**.

Önce ayır: fiyatlar eski ya da "Veri güncel değil" yazıyorsa sorun uygulamada değil yayın hattındadır: [runbook](runbook.md) 3.

1. **Sen, hemen:** dağıtımı durdur.

| Durum | Yapılacak | Sonuç |
| --- | --- | --- |
| Basamaklı dağıtım (%10, %50) | **Releases > Manage rollout > Halt rollout** | Yeni kimse almaz. Alanlarda kalır |
| %100 olmuş, öncesinde sağlam sürüm var | Aynı düğme | Yeni gelenler önceki sürümü alır. Alanlarda kalır |
| Bir testin ya da mağazanın **ilk** sürümü | Durdurulamaz; düzeltmeyi hemen yükle | - |
| İlk mağaza sürümü ve oyuncuya zarar veriyor | **Test and release > Advanced settings > App Availability > Unpublish** | Yeni kimse bulamaz. Kurulu olanlar çalışır ve düzeltmeyi alır |
| İç test | Durdurma yok; düzeltmeyi yükle | - |

   **Managed publishing** kapalı kalsın; açıkken uygulama yayından kaldırılamaz.

2. **Ajan:** hatayı önce testle yeniden üretir, düzeltir, `versionCode`'u artırır, PR açar.
3. **Sen:** 4. bölümü uygula. Sürüm notunda ne düzeldiğini yaz. Başlangıç yüzdesi:
   - Olağan durumda **%10**, sonra 8. bölümdeki basamaklar.
   - Bozuk olan **ilk sürümse** ya da oyuncular **oynayamıyorsa %100**: sağlam eski sürüm yoktur ya da bekleyen oyuncu oynayamaz.
   - Testte yüzdeyle uğraşma: **%100**.
4. **Ajan:** issue'ya belirtiyi, nedeni ve yeni testi yazar.

**Defter kuralı.** Yeni şemayla açılmış bir oyun kaydını eski kod açamaz (`LedgerTooNew`; oyuncu "uygulamayı güncelle" iletisini görür). Bu yüzden:

- Bozuk sürüm şemayı değiştirdiyse, eski koda dönüp `versionCode` artırmak çözüm **değildir**. Düzeltme yeni şemayı korur.
- Oyuncuya "sil, yeniden kur" **denmez**: ilerlemesi gider ve geri gelmez.

**Durdurulan sürüm sağlam çıkarsa** (sen): **Manage rollout > Resume rollout**.

## Kaynaklar

2026-12-25'te Play Console Yardım'dan okundu (sağlık ve devlet sayfaları yalnız arama özetinden):
[uygulama oluşturma ve metin sınırları](https://support.google.com/googleplay/android-developer/answer/9859152) ·
[metin kuralları](https://support.google.com/googleplay/android-developer/answer/9898842) ·
[ücretsizden ücretliye](https://support.google.com/googleplay/android-developer/answer/6334373) ·
[imza ve anahtar sıfırlama](https://support.google.com/googleplay/android-developer/answer/9842756) ·
[sürüm hazırlama](https://support.google.com/googleplay/android-developer/answer/9859348) ·
[incelemeye hazırlık](https://support.google.com/googleplay/android-developer/answer/9859455) ·
[veri güvenliği](https://support.google.com/googleplay/android-developer/answer/10787469) ·
[finans](https://support.google.com/googleplay/android-developer/answer/13849271) ·
[sağlık](https://support.google.com/googleplay/android-developer/answer/14738291) ·
[devlet](https://support.google.com/googleplay/android-developer/answer/9514050) ·
[hedef yaş](https://support.google.com/googleplay/android-developer/answer/9867159) ·
[içerik derecesi](https://support.google.com/googleplay/android-developer/answer/9859655) ·
[yapay zekâ görselleri](https://support.google.com/googleplay/android-developer/answer/17262077) ·
[test türleri](https://support.google.com/googleplay/android-developer/answer/9845334) ·
[12 testçi, 14 gün](https://support.google.com/googleplay/android-developer/answer/14151465) ·
[ülkeler](https://support.google.com/googleplay/android-developer/answer/7550024) ·
[aşamalı dağıtım](https://support.google.com/googleplay/android-developer/answer/6346149) ·
[%100 sürümü durdurma](https://support.google.com/googleplay/android-developer/answer/16285429) ·
[yayından kaldırma](https://support.google.com/googleplay/android-developer/answer/9859350).
Diğerleri: [Android vitals eşikleri](https://developer.android.com/topic/performance/vitals) · [GitHub Pages ve IP adresi](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages).
Hesap ücreti ve görünen bilgiler: [faz planı](superpowers/plans/2026-12-25-faz-7-hesap-yayin.md) > Dış kurallar.
