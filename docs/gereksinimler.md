# Gereksinimler

Bu doküman "ne yapılacak ve nasıl kabul edilir" sorusuna cevap verir. Vizyon: `docs/tasarim.md` (onaylı, çelişkide esas odur). Süreç: `docs/surec.md`. Kabul ölçütleri Verilen / Olduğunda / O zaman biçimindedir. Kararlar `docs/plan.md` > Kararlar tablosundandır; "öneri" etiketli değerler karar değil, hedeftir ve [Açık sorular](#açık-sorular)'da listelenir.

## İşlevsel gereksinimler

Faz sütunu `tasarim.md` > Geliştirme fazlarına göredir. Tüm "İlk sürüm" satırları aşağıda en az bir FR'ye bağlıdır.

### FR-01 Ortak piyasa: 20 kurgusal şirket
Kaynak: Sürümler (20 şirket), Piyasa ve fiyat. Faz 2 (motor), 4 (gösterim).
- Verilen: aynı tohumla üretilmiş piyasa dosyaları. Olduğunda: iki farklı telefon aynı anda açılır. O zaman: ikisi de 20 şirketin (5 sektör) aynı fiyatını ve haberini gösterir.
- Verilen: iki çalıştırma, aynı tohum. Olduğunda: motor çalışır. O zaman: çıktı bayt bayt aynıdır; farklı tohum farklı piyasa üretir.

### FR-02 Fiyat modeli: gerçek değer, haber, bilanço
Kaynak: Piyasa ve fiyat. Faz 2.
- Verilen: bir şirketin gerçek değeri. Olduğunda: fiyat zamanla ilerler. O zaman: fiyat gerçek değer etrafında dalgalanır; şirket batmaz (fiyat tabanın altına inmez).
- Verilen: temelli ve söylenti haberi (eski model, geçiş anına kadar). Olduğunda: etki süresi geçer. O zaman: temelli haber gerçek değeri kalıcı değiştirir, söylenti fiyatı oynatıp geri döner.
- Verilen: haber (yeni model, geçiş anından sonra; [ADR-0012](adr/0012-news-effect-at-once.md)). Olduğunda: haber çıkar. O zaman: haberin ilk tick'i bir saat sonraki etkinin en az %80'ini içerir; 30 dakika sonra alan, haberden ortalamada bir şey kazanmaz (±%0,15); yalnız uzun vadeli haber 21 gün sürer.
- Verilen: yeni model. Olduğunda: söylenti çıkar. O zaman: 10 dakika - 24 saat içinde doğrulanır ya da yalanlanır; yalanlanınca söylentinin etkisi o anda geri alınır.
- Verilen: model geçişi. Olduğunda: motor geçiş anını aşar. O zaman: o ana kadarki fiyatlar bayt bayt aynıdır, piyasa sıfırlanmaz.
- Verilen: bir şirket. Olduğunda: bir hafta geçer. O zaman: bilanço açıklanır (haftada bir).

### FR-03 Fiyat akışı ve grafik süreleri
Kaynak: Piyasa ve fiyat, Ekranlar (hisse ekranı). Faz 2 (üretim), 4 (gösterim).
- Verilen: piyasa 7/24 açık, tick 10 sn. Olduğunda: uygulama saate göre oynatır. O zaman: fiyat her 10 sn'de bir değişir, sunucu saatine göre aynı anı gösterir.
- Verilen: hisse ekranı. Olduğunda: 1G, 1H, 1A, Tümü seçilir. O zaman: 1G = 24 sa (1 dk mum), 1H = 7 gün, 1A = 30 gün (1 sa mum), Tümü = günlük mum gösterilir.
- Verilen: yeni genesis. Olduğunda: motor geçmişi üretir. O zaman: açılıştan önce 1 yıllık geçmiş ve tutarlı mumlar (low ≤ open,close ≤ high) vardır.

### FR-04 Al-sat ve komisyon
Kaynak: Sürümler (al-sat, komisyon). Faz 5.
- Verilen: 100.000,00 TL nakit, fiyatı 42,10 TL olan hisse. Olduğunda: 10 adet AL. O zaman: 421,00 TL + binde 1 komisyon (0,42 TL, yuvarlama yarım yukarı) düşer; hisse adedi tam sayıdır.
- Verilen: eldeki hisse. Olduğunda: SAT. O zaman: gelirden komisyon ayrıca (satışta ayrı) kesilir; alt sınır yoktur.
- Verilen: tüm tutarlar kuruş tamsayısıdır. Olduğunda: komisyon kuruş altı çıkar. O zaman: yarım yukarı yuvarlanır, en çok 2 ondalık gösterilir.
- Verilen: işlem sırasında uygulama kapanır ya da AL'a iki kez dokunulur. Olduğunda: uygulama yeniden açılır. O zaman: işlem ya tamamen vardır ya hiç yoktur; çift dokunuş istemci emir kimliğiyle tek işlem olur (tek atomik SQLite işlemi).
- Verilen: nakitten fazla tutarlı AL. Olduğunda: onay penceresi. O zaman: işlem reddedilir ve neden gösterilir (olmayan para harcanamaz; "korkutur ama engellemez" uyarılar içindir). Bekleyen fon alımına ayrılan (bloke) tutar da harcanamaz.
- Verilen: AL onay penceresi. Olduğunda: alım sonrası bu hissenin portföydeki payı %50'yi aşar (`concentration_warn_share`). O zaman: "Emin misin?" sorulur; oyuncu devam edebilir.

### FR-05 Zarar kes
Kaynak: Sürümler (zarar kes), Seviye 2. Faz 5.
- Verilen: 10 adet hisse ve 40,00 TL tetiği olan emir. Olduğunda: tick fiyatı 39,50 TL'ye düşer. O zaman: 10 adet 39,50 TL'den satılır (piyasa emri, kayma olabilir) ve komisyon kesilir.
- Verilen: uygulama kapalıyken fiyat tetiğin altına inmiş. Olduğunda: uygulama açılır. O zaman: emir geriye dönük, tetiklendiği tick'in fiyatından uygulanır ve "Sen yokken" özetinde görünür. Kapalılık tick dosyalarından (yaklaşık 2 gün) uzunsa tetik saatlik, sonra günlük mumdan bulunur ve fiyat yaklaşık olur ([`veri-modeli.md`](veri-modeli.md) §7).
- Verilen: etkin zarar kesi olan hisse. Olduğunda: ikinci emir verilir ya da hissenin tamamı elle satılır. O zaman: ikinci emir reddedilir (hisse başına tek etkin emir); tam satış emri kendiliğinden iptal eder.

### FR-06 Fonlar
Kaynak: Sürümler (fonlar), Kararlar #7 (6 ondalık pay). Faz 2 (NAV), 5 (işlem).
- Verilen: sektör fonu ve 2 bağımsız fon (para piyasası tipi ve daha oynak olanı). Olduğunda: motor günde bir NAV üretir. O zaman: sektör fonu üyelerini izler, para piyasası fonu düşmez, risk değeri 1-7 aralığındadır.
- Verilen: fon alımı. Olduğunda: 100,00 TL'lik AL. O zaman: emir bir sonraki günlük NAV'dan gerçekleşir; pay 6 ondalığa kesirli alınır; komisyon hisselerle aynıdır (binde 1, alış ve satışta ayrı) ([ADR-0011](adr/0011-forward-priced-fund-orders.md)).
- Verilen: bekleyen fon emri. Olduğunda: NAV henüz gelmemiştir. O zaman: alım tutarı ve komisyonu bloke görünür, satıştaki pay ikinci kez satılamaz, emir iptal edilebilir.

### FR-07 Temettü
Kaynak: Sürümler (temettü). Faz 2 (olay), 5 (ödeme).
- Verilen: temettü dağıtan şirket ve ex anında elde 10 adet hisse. Olduğunda: ex anı gelir. O zaman: hak, hak kullanım (ex) anında eldeki adede göredir; adet × temettü o anda nakde yazılır (motorda ayrı ödeme günü yoktur) ve fiyat temettü kadar düşer.
- Verilen: ex anı uygulama kapalıyken geçmiş. Olduğunda: uygulama açılır. O zaman: kaçırılan temettü, ex anındaki adetle işlenir, tek kez (temettü yayın dosyasında 400 gün durur).

### FR-08 Portföy
Kaynak: Ekranlar (hisse ekranı, Portföy). Faz 5.
- Verilen: açık pozisyonlar. Olduğunda: Portföy açılır. O zaman: her pozisyonun adedi, maliyeti, kâr/zararı ve toplam dağılım görünür; hisse ekranında yalnızca fiyat, grafik, AL/SAT ve eldeki adet vardır.
- Verilen: işlem yapmış oyuncu. Olduğunda: Portföy açılır. O zaman: son 20 hareket (alım, satım, zarar kes, fon emri, temettü) listelenir; maliyet ortalamadır ve alış komisyonunu içerir, temettü maliyeti düşürmez.
- Verilen: kayıt telefonda. Olduğunda: uygulama yeniden başlar. O zaman: nakit, pozisyon ve emirler aynen geri gelir (şema sürümlü yerel veritabanı).

### FR-09 Haberler
Kaynak: Sürümler (haberler), Piyasa ve fiyat. Faz 2 (üretim), 6 (gösterim).
- Verilen: motor haber üretir. Olduğunda: dosya yazılır. O zaman: haber yalnızca `template_id` + `params` taşır, görünen metin yoktur; gerçek değer/etki gücü dosyada yer almaz.
- Verilen: yeni modelde bir söylentinin sonucu. Olduğunda: dosya yazılır. O zaman: takip haberi `follow_up_of` ile söylentiyi gösterir; söylentinin kendisinde sonuca dair işaret yoktur.
- Verilen: haber listesi. Olduğunda: Haber sekmesi ya da hisse sağ üstündeki Haber düğmesi açılır. O zaman: tüm haberler ya da o şirketin haberleri Türkçe şablondan çizilir.

### FR-10 Sinyaller 10'da 7
Kaynak: İlke (sinyaller her zaman tutmaz). Faz 2 (oran), 6 (gösterim).
Tanım (karar, 2026-12-23): sinyal = söylenti (`kind = rumor`); sinyalin tutması = sonradan doğrulanması (`rumor_confirmed`). Doğrulama ve yalanlama haberleri Faz 6a haber modeliyle, geçiş anından sonra gelir (ADR-0012).
- Verilen: uzun bir haber akışı. Olduğunda: sinyallerin sonucu ölçülür. O zaman: plan hedefi ≥ 1000 sinyal; test en az 500 sinyalde doğru oranının 0,65-0,75 aralığında olduğunu doğrular (`signal_accuracy` = 0,7; plan 2.5; `test_news.py::test_signal_accuracy`).
- Verilen: yeni haber modeli. Olduğunda: söylentiler sonuçlanır. O zaman: `signal_accuracy` söylentilerin doğrulanma oranıdır (10'da 7); söylentiyi alıp 24 saat tutmanın beklenen kazancı sıfırdır.

### FR-11 Dersler ve tuzaklar
Kaynak: Dersler, seviye ve ofis. Faz 6.
- Verilen: seviye 1-3 dersleri. Olduğunda: Eğitim sekmesi açılır. O zaman: her ders kısa anlatım, örnek ve mini görevden oluşur, tamamlanma oranı görünür.
- Verilen: oyunda süresi kısaltılan konu (ör. bilanço). Olduğunda: ders biter. O zaman: "Unutma: gerçek hayatta" notu vardır.
- Verilen: yeni oyuncu. Olduğunda: bir konuyla ilk kez karşılaşır. O zaman: geçilebilir bir pop-up çıkar.

### FR-12 Seviyeler ve ofis
Kaynak: Dersler, seviye ve ofis. Faz 6.
Kod vardır (Faz 6). Küçük ve büyük ofis görselleri henüz yoktur; 2. ve 3. seviyede ev masası görseli görünür.
- Verilen: oyuncu 1. seviyede. Olduğunda: atlama şartlarını sağlar. O zaman: seviye ve ofis arka planı değişir, unvan geri alınmaz; seviyesi gelmeyen araçlar kilitlidir (2. seviye: zarar kes, sektör fonu, mum grafiği; 3. seviye: göstergeler, şirket değer tablosu).
- Verilen: atlama şartları. Olduğunda: seviye değerlendirilir. O zaman: ikisi birlikte aranır: (1) toplam değer arka arkaya 3 piyasa günü kapanışında başlangıç parasının en az %2 (3. seviye için 7 gün, %10) üstündedir ve en büyük tek hisse toplamın en çok %50'sidir; (2) bulunulan seviyenin bütün dersleri tamamdır. Uygulama kapalıyken geçen günler sayılır.
- Verilen: `config/levels.json`. Olduğunda: rakam değişir ve `scripts/sync_config.py` çalışır. O zaman: kod değişmeden yeni şart geçerli olur, kazanılmış unvanlar kalır; geçersiz dosya (bilinmeyen tür ya da alan, yanlış seviye sırası, aralık dışı rakam) nedeni yazılarak reddedilir.
- Verilen: herhangi bir seviyede temettü hakkı. Olduğunda: ex anı gelir. O zaman: para her seviyede ödenir (FR-07). Temettü dersi 2. seviyenin dersidir; bütün dersler gibi her seviyede okunabilir.
- Verilen: büyük ofis. Olduğunda: haber akışı izlenir. O zaman: haber erken ya da fiyat ucuz verilmez (ofis rahatlık sağlar, kazanç sağlamaz).

### FR-13 Kayıtsız (misafir) oynama
Kaynak: Ekranlar (giriş). Faz 7. İlk mağaza sürümü yalnız misafirle çıkar ([ADR-0013](adr/0013-guest-without-server-identity.md)).
- Verilen: yeni kurulum. Olduğunda: uygulama açılır. O zaman: kayıt istenmeden oynanır; misafirin sunucuda kimliği yoktur ve sunucuya oyuncu verisi gitmez.
- Verilen: uyarıyı görmemiş misafir. Olduğunda: ilk işlemini yapar (tur geçildiyse de) ya da işlemi olan eski defteriyle uygulamayı açar. O zaman: bir kez "İlerlemen yalnız bu telefonda durur. Uygulamayı silersen ya da telefon değiştirirsen kaybolur." yazar; aynı bilgi Profil'de kalıcı durur.

### FR-14 Hesap ve geri yükleme
Kaynak: Ekranlar (giriş), Teknik yapı. Faz 7, Bölüm C: ilk mağaza sürümünden sonraki sürüm.
- Verilen: ilerlemesi olan misafir. Olduğunda: hesap açar (Google; e-posta ayrıca kararlaştırılır). O zaman: defter hesaba yüklenir, telefondaki ilerleme değişmez.
- Verilen: hesabında kopya olan oyuncu. Olduğunda: yeni telefonda giriş yapar. O zaman: defter geri gelir; para, hisse, emir, unvan ve dersler aynıdır.

### FR-15 Tur ve "Sen yokken" özeti
Kaynak: Ekranlar (akış). Faz 7.

**Tur** (en çok 2 dakika):
- Verilen: hiç işlemi olmayan yeni defter ve inmiş piyasa verisi. Olduğunda: uygulama açılır. O zaman: tur gerçek ekranların üstünde adım adım ilerler: monitöre dokun → bir hisse seç → AL → adet gir ve onayla → "İlk hisseni aldın. Değeri Portföy'de." Veri yoksa tur bekler.
- Verilen: tur. O zaman: alım gerçektir (deftere yazılır, komisyon kesilir), hazır adet 1'dir, hisseyi oyuncu seçer ve bunun öneri olmadığı yazar. "Turu geç" her adımda görünür. Tur sırasında ders pop-up'ı çıkmaz ve görüldü sayılmaz.
- Verilen: tur bitmeden kapanan uygulama. Olduğunda: yeniden açılır. O zaman: tur baştan başlar; alım yapıldıysa bitmiş sayılır. Geçilen ya da biten tur bir daha çıkmaz.

**"Sen yokken" özeti:**
- Verilen: uygulamadan ayrılmış oyuncu. Olduğunda: geri döner, sunucuya ulaşılır ve kaçan olaylar uygulanır. O zaman: aşağıdaki tabloya göre özet görünür. İnternet yoksa özet bekler, oyun beklemez.

| Yokluk | Para olayı var | Para olayı yok |
| --- | --- | --- |
| 1 saatten az | Altta kısa bildirim, pencere yok | Hiçbir şey |
| 1-8 saat | Pencere | Hiçbir şey |
| 8 saat - 7 gün | Pencere: değer değişimi, olaylar, en çok 3 haber | Aynı pencere, "Emirlerinde ve temettüde hareket olmadı" |
| 7 günden çok | Aynı; süre günle yazılır, "7 günden eski haberlerin çoğu listede yok" eklenir | Aynı |

- **Para olayı:** zarar kes satışı, kapanan zarar kes, gerçekleşen ya da gerçekleşmeyen fon emri, 0'dan büyük temettü. En yeni 5 satır yazılır, fazlası "ve {n} hareket daha" olur ve Portföy'e götürür. Yokluk 2 günü geçtiyse ve satış varsa fiyatın yaklaşık olduğu yazılır.
- **Süre ve değer:** süre piyasa zamanıyla (imleçle) ölçülür, cihaz saatiyle değil. Değer değişimi = şimdiki toplam − ayrılırkenki toplam; biri bilinmiyorsa satır çıkmaz.
- **Haber:** yalnız eldeki ya da yokken satılan şirketlerin en yeni 3 haberi; iyi/kötü etiketi ve "al/sat" sözü yoktur. Yeni unvan varsa tek satır yazılır.
- Verilen: özet görülmeden kapanan uygulama. Olduğunda: yeniden açılır. O zaman: aynı özet yeniden çıkar; görülen özet bir daha çıkmaz.
- Verilen: açılışta birden çok pencere. O zaman: sıra piyasa sıfırlama penceresi ya da tur → misafir uyarısı → özet → seviye penceresi → ders pop-up'ı olur; pencere pencerenin üstüne çıkmaz, açık işlem penceresi beklenir.
- Verilen: açık uygulama. Olduğunda: zarar kes çalışır ya da fon emri kapanır. O zaman: aynı cümle altta bildirim olarak bir kez görünür.

### FR-16 Gezinme ve ekranlar
Kaynak: Ekranlar ve akış. Faz 4.
- Verilen: uygulama açılır. O zaman: ofis görünür; ana sekmeler Ofis, Eğitim, Profil ve ayarlar.
- Verilen: ofis. Olduğunda: monitöre dokunulur. O zaman: Piyasa, Haber, Portföy sekmeli tam ekran monitör açılır; "← Ofis" geri döner.

### FR-17 İnternetsiz devam
Kaynak: Geliştirme fazları (Faz 4). Faz 4.
- Verilen: son indirilmiş veri. Olduğunda: bağlantı yok. O zaman: uygulama son veriyle açılır, bayat veri uyarısı gösterir, ders çalışır. İşlem yalnız indirilmiş fiyat penceresi içinde (en çok 18 saat) çalışır; pencere bitince kapalıdır.

### FR-18 Motorun kesintisiz devamı
Kaynak: Teknik yapı (sürekli çalışma). Faz 2.
- Verilen: motor yarıda kesilmiş. Olduğunda: yeniden çalışır. O zaman: kaydedilmiş durumdan, kesintisiz çalışmış gibi aynı fiyatlarla devam eder.
- Verilen: durum dosyası bozuk ya da tohum/anahtar yanlış. Olduğunda: motor çalışır. O zaman: çıkış kodu 3 ile durur, çıktıyı bozmaz.

### FR-19 Yayın hattı
Kaynak: Teknik yapı (yayın). Faz 3.
- Verilen: zamanlanmış çalışma. Olduğunda: günde birkaç kez tetiklenir. O zaman: (Actions her 6 sa'te, cron `17 */6 * * *`) sonraki 12 sa fiyat ve haber dosyaları ücretsiz barındırmaya yüklenir ve şifreli durum repoya yazılır; uygulama güncellemesi gerekmez.
- Verilen: yayın durmuş. Olduğunda: manifestin `generated_at_ms` değeri 8 sa'ten eski olur. O zaman: izleme kırmızı alarm verir (plan 3.1, 3.4).

## İşlevsel olmayan gereksinimler

| No | Gereksinim | Değer | Durum |
| --- | --- | --- | --- |
| NFR-01 | Monitöre geçiş süresi | ≤ 0,5 sn | Karar (`tasarim.md`) |
| NFR-02 | Uygulama açılışı (orta segment Android) | ≤ 3 sn | Öneri |
| NFR-03 | İnternetsiz çalışma | Son veriyle tüm yerel özellikler çalışır (işlem: yalnız indirilmiş pencere içinde, FR-17) | Karar (Faz 4) |
| NFR-04 | İlk indirme boyutu | ≤ 2 MB (1 yıllık geçmiş dahil); ölçülen 815 KiB (2026-12-17) | Öneri |
| NFR-05 | Yayın hattı gecikme toleransı | ≥ 6 sa (pencere 12 sa, her çalışmada yenilenir) | Öneri |
| NFR-06 | Determinizm | Aynı tohum ve girdi aynı çıktı; bölünmüş ve tek seferlik ilerleme aynı | Karar |
| NFR-07 | Kişisel veri en az | Misafirden hiçbir kişisel veri toplanmaz; hesapta (sonraki sürüm) yalnızca e-posta, kullanıcı kimliği ve ilerleme | Karar |
| NFR-08 | Yaş uyumu | Play Console'da 13+; gerçek para, şans kutusu, yatırım tavsiyesi yok | Karar |
| NFR-09 | Erişilebilirlik | Yazı ölçeği %200'de taşma yok; renge tek başına anlam yüklenmez (▲▼ simgesi de var) | Öneri |
| NFR-10 | Çeviri hazırlığı | Ekran metni ARB'de, motor `template_id`+`params`; ilk sürüm Türkçe | Karar |
| NFR-11 | Yön | Yalnızca dikey; yatay zorlamada dikey kalır | Karar |
| NFR-12 | Desteklenen en eski Android | `minSdk` 24 (Android 7.0). Bugün `flutter.minSdkVersion` ile aynıdır (`app/android/app/build.gradle.kts`, Flutter 3.50.3); Flutter yükseltmesi bu değeri kendiliğinden değiştirmemelidir | Karar (2026-12-25) |
| NFR-13 | Para doğruluğu | Kuruş tamsayı, en çok 2 ondalık; kuruş altı yarım yukarı | Karar |
| NFR-14 | Gizli bilgi | Tohum, anahtar, imza dosyaları ve Supabase servis anahtarı commit edilmez | Karar (`CLAUDE.md`; Supabase: [ADR-0008](adr/0008-supabase-instead-of-firebase.md)) |

Ölçüm yöntemleri NFR-01, 02, 04, 09 için Faz 4 planında yazılır; ölçülmeden NFR kapatılmaz.

Faz 4 ölçüm kaydı (2026-12-18). Referans cihaz: Samsung Galaxy A36 5G (SM-A366B), Android 17 (API 37). Karşılaştırma: emülatör `stockgame_test` (sdk_gphone64_x86_64, API 37):

- NFR-01: `app/integration_test/monitor_transition_test.dart`, profil modunda; 10 ölçümün en kötüsü: A36'da 427 ms (diğerleri 259-272 ms; ilk geçiş en yavaş), emülatörde 301 ms. Geçti.
- NFR-02: sürüm derlemesinde `adb shell am start -W -S io.github.erenbag.stockgame/.MainActivity` çıktısındaki `TotalTime` (ofisin ilk karesine kadar süre; Flutter'da doğrudan `reportFullyDrawn` API'si yok, platform kanalı eklenmez); 5 çalıştırmanın ortancası: A36'da 480 ms (469-515 ms), emülatörde 764 ms (700-794 ms). Geçti.
- NFR-03: uçak modunda soğuk açılış (A36 ve emülatör): son indirilen veriyle açıldı, fiyatlar 10 sn'de bir değişti. Geçti.
- NFR-04: temiz kurulumda canlı siteden ilk indirme (`MarketRepository.bytesDownloaded`, debug günlüğü): A36'da 1.035.986 bayt, emülatörde 828.218 bayt (fark: ölçüm anındaki tick pencere sayısı). Geçti.
- NFR-11: yatay döndürme zorlandı (`user_rotation 1`), uygulama dikey kaldı (A36 ve emülatör). Geçti.

Faz 5 deneme kaydı (2026-12-23, `fa1d92e`; yalnız emülatör `stockgame_test`, API 37). Telefonda NFR-01 ve NFR-02 ölçümü henüz yapılmadı:

- Elle denenenler geçti: alış, satış, "Emin misin?", zarar kes (açıkken ve kapalıyken tetiklenme), fon emri ve iptali, uçak modunda işlem (NFR-03), saat 6 saat ileri, bölünmüş ekran, %200 yazı, `pm clear`. Her denemeden sonra defter denetimleri bulgu vermedi. Kritik ya da önemli hata çıkmadı.
- NFR-13: AL'a basılırken uygulama 30 kez zorla durduruldu: 12'sinde tek işlem, 18'inde hiç; yarım ya da çift kayıt yok. Güç kesintisi denenmedi.
- Fon alış emrinin gerçekleşmesi yalnız ileri alınmış saatle görüldü; gerçek 00:00'da ve satış emrinde denenmedi.
- Soğuk açılış (sürüm derlemesi, ortanca) 3.515 ms; aynı koşullarda 0.2.0 3.562 ms. Emülatör o gün Faz 4'tekinden yaklaşık 4,6 kat yavaştı ve monitöre geçiş iki sürümde de 500 ms'yi aştı (en kötü 735 ve 733 ms). Bu sayılar hedefle karşılaştırılmaz; yalnız iki sürüm arasında fark görülmediğini gösterir.
- APK boyutu (sürüm derlemesi, üç ABI): 60.335.544 bayt; 0.2.0 48.439.114 bayt (+11.896.430, %24,6). Yalnız arm64-v8a: 20.763.360 bayt. Artış `libsqlite3.so` ve `libapp.so`'dan.

Kabul ölçütleri:
- **NFR-01.** Verilen: ofis açık. Olduğunda: monitöre dokunulur. O zaman: piyasa ekranı ≤ 0,5 sn'de tam görünür.
- **NFR-02.** Verilen: orta segment Android cihaz, soğuk başlangıç. O zaman: ofis ≤ 3 sn'de etkileşime hazırdır.
- **NFR-03.** Verilen: uçak modu. O zaman: FR-17 geçerlidir.
- **NFR-04.** Verilen: temiz kurulum. Olduğunda: ilk veri indirilir. O zaman: toplam indirme ≤ 2 MB.
- **NFR-05.** Verilen: bir çalışma 6 sa gecikir. O zaman: telefonlarda fiyat akışı kesilmez (pencere yeterince ileriyi kapsar).
- **NFR-06.** Bkz. FR-01, FR-18 ve izlenebilirlik tablosu.
- **NFR-09.** Verilen: yazı ölçeği %200. O zaman: hiçbir ekranda taşma yok; yükseliş/düşüş simgeyle de belirtilir.
- **NFR-11.** Verilen: cihaz yatay çevrilir. O zaman: uygulama dikey kalır.

## İzlenebilirlik

Faz 2 testleri `engine/tests/` altındadır. Faz 3-7 satırlarının test sütunu o fazın planında doldurulur. `—`: henüz yok.

| Gereksinim | Faz / issue | Test |
| --- | --- | --- |
| FR-01 | 2; 4 (#26, #27, #28) | `test_universe.py::test_twenty_companies_five_sectors_four_each`, `test_simulator.py::test_same_seed_same_market`, `::test_different_seed_different_market`, `::test_adding_company_does_not_change_others`; uygulama: `schema_test.dart::universe has 20 companies`, `fixture_site_test.dart::fixture site loads with manifest and 20 companies`, `market_list_test.dart::the fixture lists all 20 companies in universe order`, `server_clock_test.dart::device clock 2 h ahead: nowMs matches server time within 1000 ms`, `market_playback_test.dart::matches the tick at now` |
| FR-02 | 2 | `test_model.py::test_zero_noise_converges_to_value`, `::test_floor_holds`, `::test_rumor_decays_by_half`, `::test_fundamental_is_permanent_rumor_is_not`, `test_corporate.py::test_earnings_time_weekday`, `::test_net_income_follows_fundamental_value`, `test_simulator.py::test_fifty_seeds_one_year_stay_in_bounds`; yeni model: `test_news_edge.py`, `test_simulator_v2.py::test_rumor_and_follow_up_reach_the_price_at_once`, `::test_long_term_news_runs_on_for_21_days`, `test_model_switch.py::test_prices_differ_from_the_old_model_only_after_the_switch` |
| FR-03 | 2; 4 (#27, #29) | `test_history.py::test_aggregate_ohlc`, `::test_ohlc_invariant`, `::test_genesis_shapes`, `test_publish.py::test_tick_window_shape`, `::test_tick_windows_are_continuous_with_candles`; oynatma ve grafik: `market_playback_test.dart::window start, mid-step and last ms of a step`, `::ms after the end of a window is index 0 of the next window`, `ticker_test.dart::notifies once per 10 s boundary and never in between`, `market_list_test.dart::advancing the clock 10 s updates the price`, `chart_series_test.dart::ranges`, `stock_screen_test.dart::changing period passes that period to the series builder` |
| FR-04 | 5 (#31, #32, #37) | `trade_sheet_test.dart` (tutarlar, çift dokunuş, "En çok", "Emin misin?", ret ve yeniden deneme), `trade_preview_test.dart`, `portfolio_view_test.dart::concentrationBpAfterBuy`, `trade_math_test.dart`, `stock_trade_test.dart` (`::T-01 trade_exception_mid_transaction_rolls_back`, `::T-04 duplicate_client_order_id_applies_once`, `::T-07 insufficient_cash_rejected`), `crash_test.dart::T-02 killed_process_mid_trade_keeps_invariants`, `random_sequences_test.dart::T-17 random_operation_sequences_keep_invariants` |
| FR-05 | 5 (#33) | `stop_order_test.dart` (`::one active order per stock`, `::T-25 full_sale_cancels_stop`), `catch_up_test.dart::T-09 retroactive_stop_loss_applied_once`, `market_events_test.dart` (grup `stop-loss from ticks` ve `stop-loss from candles`); ekran: `stop_sheet_test.dart` (koyma, sınırlar, çift dokunuş, iptal, pencere açıkken tetiklenme, tam satış notu) |
| FR-06 | 2; 5 (#34) | `test_funds.py::test_sector_nav_tracks_members`, `::test_money_market_never_falls_and_grows_about_10pct`, `::test_nav_time_is_midnight_istanbul`, `test_universe.py::test_seven_funds`, `::test_risk_in_range`; işlem: `fund_test.dart` (liste, bekleyen emir, iptal, "En çok", "Tümünü sat", gerçekleşme zamanı), `fund_order_preview_test.dart`, `fund_order_test.dart` (`::T-24 fund_order_fills_at_next_nav`, `::cancelling releases the cash`) |
| FR-07 | 2; 5 (#35) | `test_corporate.py::test_dividend_only_every_fourth_week_and_payers`, `::test_dividend_amount`, `::test_ex_two_days_after_announce`, `test_model.py::test_dividend_lowers_price_by_amount`, `test_simulator.py::test_dividend_paid_and_price_drops`; ödeme: `catch_up_test.dart::T-10 dividend_applied_once_with_qty_at_ex`, `portfolio_test.dart::dividends and funds that came while away` |
| FR-08 | 5 (#36, #37) | `portfolio_view_test.dart`, `movements_test.dart`, `portfolio_test.dart` (değerler, bilinmeyen fiyat, `::the last 20 of 21`, `::FR-08: the same screen after a restart`), `stock_trade_test.dart::trades are there after the file is reopened`, `migration_test.dart` |
| FR-09 | 2; 6 (#38) | `test_news.py::test_templates_valid`, `::test_news_is_pure`, `::test_fundamental_effect_matches_direction`, `test_publish.py::test_news_has_template_ids_only`, `::test_published_files_hide_internal_values`; yeni model: `test_news_v2.py::test_templates`, `test_simulator_v2.py::test_a_follow_up_is_not_published_before_its_window`, `test_model_switch.py::test_no_secret_in_the_files_across_the_switch`; akış: `news_feed_test.dart::news at now is shown, 1 ms later is not`, `::7 days for everything but long-term news`, `::a company sees its own news and that of its sector`; ekran: `news_test.dart::days, labels, times and texts, the newest first`, `::its own news and that of its sector`, `::unknown templates, companies, sectors and kinds`, `news_texts_test.dart::every template of the engine has the text of its file`, `test_news_arb.py::test_template_has_its_text_in_both_languages` |
| FR-10 | 2; 6 (Faz 6 öğesi, ayrı issue yok) | `test_news.py::test_signal_accuracy`, `::test_rates_and_mix`; yeni model: `test_news_v2.py::test_every_rumor_gets_exactly_one_follow_up`, `::test_config_accuracy_is_the_share_of_confirmed_rumors`, `test_news_edge.py::test_a_rumor_is_worth_nothing_on_average`; ekran: `news_test.dart::a denial comes with its rumour, and nothing tells before`, `::a confirmation; its rumour is older than yesterday`, `news_feed_test.dart::without a listed rumour the follow-up stands alone`; ders: `news_test.dart::the tab offers haber, the next time tuzak-soylenti` |
| FR-11 | 6 (#39) | `lessons_test.dart::has 17 different ids; 5, 8 and 4 lessons per level`, `::every lesson has a file`, `::gives no advice and promises nothing`, `lesson_loader_test.dart::reads every field`, `::falls back to Turkish when the language has no file`; ekran: `education_test.dart::has the level, its lessons and the next one`, `::a wrong answer explains and can be tried again; the right one completes`, `lesson_popup_test.dart::the first stock screen offers al-sat`, `::"not now" is for good, also after a restart`, `::one per opening: the other comes at the next one` |
| FR-12 | 6 (#40, #41, #42; seviye rakamları #20) | Şart dosyası: `test_sync_config.py::test_writes_level_rules`, `::test_rejects_level_numbers_out_of_range`, `::test_rejects_malformed_levels`, `level_condition_test.dart`; seviye: `day_closes_test.dart::40 days away give 40 closes`, `level_rules_test.dart::one bad close starts the count again`, `::a stock may be exactly half of the total, not a kurus more`, `::levels of the tools`, `progress_test.dart::3 good days and the 5 lessons give level 2, once`, `::after 40 days away the title is of the day it was earned`, `::a title is kept when the portfolio falls by 30%`; kilit: `level_lock_test.dart::level 1 cannot place one, level 2 can`, `::level 1 cannot buy one, but the other funds`, `lock_test.dart::opens at once when the level rises`, `candle_chart_test.dart::candles are locked and lead to the level window`, `indicator_test.dart::indicators are locked at level 2`, `ui/valuation_test.dart::locked at level 2: what it is and when it opens`; mum, gösterge ve oranlar: `indicators_test.dart::Wilder smoothing`, `domain/valuation_test.dart::price to earnings and price to book, times 100`; pencereler ve ofis: `level_test.dart::of a new player`, `::two at once are one window`, `office_test.dart::shows the picture of the level`, `::shows the home desk while that picture is not in the app` |
| FR-13 | 7 (#43) | — |
| FR-14 | 7 (#43, #44) | — |
| FR-15 | 7 (#45) | — |
| FR-16 | 4 (#28) | `app_shell_test.dart::opens on the office with bottom tabs and level chip`, `::bottom tabs switch to learn and profile placeholders`, `::tapping the monitor opens it; "← Ofis" returns`, `::Android back returns from the monitor to the office`, `::monitor tabs show their bodies`; `integration_test/monitor_transition_test.dart` |
| FR-17 | 4 (#30) | `offline_test.dart::cache + failed refresh inside the window: list, no banner`, `::clock past the last window: banner, last prices, no crash`, `::banner appears when time crosses the window end, no refresh`, `::reconnect with fresh data removes the banner`, `::no cache + failed refresh: empty state, retry calls refresh`, `market_repository_test.dart::mid-staging failure leaves current intact; stale staging is cleaned`; cihazda elle (NFR-03); işlem penceresi: `account_controller_test.dart::offline with a clock far ahead stops at the end of the data` |
| FR-18 | 2 | `test_state.py::test_resume_equals_uninterrupted`, `::test_roundtrip_exact`, `::test_tampered_file_rejected`, `test_cli.py::test_cli_corrupted_state_exits_3`, `::test_cli_advance_twice_same_now_is_idempotent`, `::test_advance_refuses_output_behind_state` |
| FR-19 | 3 (#22, #23, #24, #25) | `test_publish.py::test_expected_files_exist`, `::test_window_seam_matches_uninterrupted_run`, `test_cli.py::test_manifest_drops_old_windows`; iş akışı: — |
| NFR-01 | 4 (#28) | `integration_test/monitor_transition_test.dart` (A36: 427 ms) |
| NFR-02 | 4 | `am start -W` elle ölçüm (A36: ortanca 480 ms) |
| NFR-03 | 4 (#30) | Cihazda elle (2026-12-18) |
| NFR-04 | 3-4 | Canlıda ölçüldü (`fetch`, 2026-12-17): 12 dosya, 834.648 bayt; uygulamada A36 temiz kurulum 1.035.986 bayt (2026-12-18) |
| NFR-05 | 3 (#22, #25) | — |
| NFR-06 | 2 | `test_golden.py::test_golden_genesis_and_first_window`, `test_rng.py::test_golden_values`, `test_simulator.py::test_split_advance_equals_single`, `::test_mixed_step_deterministic_and_split_invariant`, `test_cli.py::test_split_advance_equals_single_advance`, `test_publish.py::test_publish_bytes_deterministic`, `test_state.py::test_resume_equals_uninterrupted`; çapraz işletim sistemi: #11 |
| NFR-07 | 5; 7 (#43, #46) | `test_state.py::test_state_stores_fingerprint_not_seed` (motor), `ledger/schema_test.dart::install ids are random version 4 UUIDs`; gizlilik metni: `privacy_test.dart::the screen and the web page say the same`, `test_web_pages.py`; hesap: — |
| NFR-08 | 7 (#46) | — |
| NFR-09 | 4 (#52) | `accessibility_test.dart` (grup `accessibility 200%` ve `accessibility 100%`: ofis, monitör sekmeleri, hisse, boş durum, bant), `market_list_test.dart::semantics read the phrase, not the arrow`; TalkBack elle: `erisilebilirlik-kontrol.md` |
| NFR-10 | 2; 4; 6 | `test_news.py::test_templates_valid`, `test_publish.py::test_news_has_template_ids_only`; ARB: #15, #16, `test_news_arb.py::test_template_has_its_text_in_both_languages`; dil başına ders: `lesson_loader_test.dart::loads the requested language` |
| NFR-11 | 1 (yapıldı); 4 | Faz 1'de emülatörde ve Faz 4'te A36'da elle doğrulandı; manifestte `screenOrientation="portrait"` ve `main.dart` `setPreferredOrientations`; otomatik test: — |
| NFR-12 | 4, 7 (#46) | — |
| NFR-13 | 2; 5 | `test_model.py::test_price_kurus_rounding`; komisyon, pay ve maliyet yuvarlaması: `trade_math_test.dart` (grup `commissionKurus`, `rounding_vectors_match_adr_0005`), aynı vektörlerle `test_rounding_vectors.py::test_vector_follows_the_rounding_rule`; tamsayı sütunlar: `ledger/schema_test.dart::T-28 non_integer_values_rejected` |
| NFR-14 | 2, 3 | `test_state.py::test_encrypted_file_hides_plaintext`, `::test_state_stores_fingerprint_not_seed`, `test_publish.py::test_published_files_hide_internal_values` |

## Açık sorular

Uydurulmadı; karar gelene kadar ilgili değer "öneri"dir.

1. **Uygulama açılış süresi (NFR-02):** ≤ 3 sn hedefi karar değil; "orta segment" cihaz tanımı yok. Faz 4'te referans cihaz Samsung Galaxy A36 5G seçildi ve ölçüldü (ortanca 480 ms); hedef hâlâ öneri.
2. **İlk indirme boyutu (NFR-04):** ≤ 2 MB hedefi öneri; canlıya almada ölçüldü: 1 yıllık geçmiş ve 3 tick penceresiyle 834.648 bayt (815 KiB; en büyüğü `candles/1m.json.gz` 292 KiB) (APK boyutu bu sayıya dahil mi, ayrı mı?).
3. **Gecikme toleransı (NFR-05):** ≥ 6 sa öneri. Pencere 12 sa ve her çalışma yeniler (`plan.md`); 6 sa hedefinin tanımı (en kötü çalıştırma boşluğu mu?) onaylanmalı.
4. **Desteklenen en eski Android (NFR-12):** kapandı (2026-12-25). `minSdk` 24, Android 7.0.
5. **Erişilebilirlik (NFR-09):** %200 yazı ölçeği hedefi öneri; ekran okuyucu ve kontrast oranı kapsamı belirsiz.
6. **AL ekranında risk göstergesi ve büyük alımda "Emin misin?":** kapandı (2026-12-23). Alım sonrası tek hissenin payı portföyün %50'sini aşınca uyarılır, engellenmez (FR-04).
7. **"Sen yokken" özetinin kapsamı ve 2 dakikalık turun içeriği (`tasarim.md` > öneri):** kapandı (2026-12-25). Özet tablosu ve tur adımları FR-15'te.
8. **Seviye atlama şartları ve unvanlar (FR-12):** kapandı (2026-12-23, #20). Şartlar FR-12'de ve `config/levels.json`'da; unvanlar Stajyer, Yatırımcı, Uzman. Rakamlar oynanışa göre değişebilir.
9. **Zarar kes tetiği kapalıyken (FR-05):** kapandı (2026-12-23). Tick yoksa saatlik, sonra günlük mumdan bulunur (FR-05, `veri-modeli.md` §7).
10. **Sinyalin tanımı (FR-10):** kapandı (2026-12-23). Sinyal = söylenti, tutması = doğrulanması (FR-10).

2. aşama özellikleri (kaldıraç, açığa satış, halka arz, opsiyon, fiyat etkisi, bulmaca, lig, bildirimler) bu dokümanın kapsamı dışındadır; fiyat etkisi için motor yapısı hazırdır (`test_simulator.py::test_no_impact_equals_default`, `::test_constant_impact_raises_prices`).
