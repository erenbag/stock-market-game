# Borsa Oyunu: Tasarım Dokümanı

Dec 14, 2026 · @Eren

## Amaç ve ilkeler

Kurgusal bir borsada oynayarak borsa öğreten, dikey ekranlı mobil oyun. Hedef: canlıya çıkabilecek, disiplinler arası bir CV projesi. Kitle: borsayı bilmeyenler, 18 yaş altı dahil.

- Gerçek para, gerçek şirket adı ve gerçek borsa verisi yok (veri dağıtımı lisans ister).
- Yatırım tavsiyesi ve şans kutusu yok; mümkün olduğunca az kişisel veri toplanır.
- Gerçek para oyun içi avantaj satın almaz. Oyun içi para ise seviye atlamanın ve sıralamanın ölçüsüdür; ilerleme öğrenmeyle açılır.
- Sinyaller her zaman tutmaz (söylentilerin 10'da 7'si doğrulanır), yoksa oyuncu yanlış güven öğrenir.
- Oyun korkutur ama hamleyi engellemez.

## Sürümler

| Özellik | Ne zaman |
| --- | --- |
| 20 kurgusal şirket, sürekli akan ortak piyasa | İlk sürüm |
| Al-sat, küçük komisyon, zarar kes | İlk sürüm |
| Basit yatırım fonları ve temettü | İlk sürüm |
| Haberler, portföy, temel dersler ve tuzaklar | İlk sürüm |
| Seviyeyle değişen ofis, kayıtsız oynama | İlk sürüm |
| Kaldıraç, açığa satış, VİOP | 2. aşama |
| Halka arz, bedelli ve bedelsiz sermaye artırımı | 2. aşama |
| Opsiyon, varant | 2. aşama |
| Fiyat etkisi, balina oyuncular, manipülasyon dersi | 2. aşama |
| Bulmaca (Yükselir mi, düşer mi?) | 2. aşama |
| Arkadaş ligi | Temeller oturunca |
| Bildirimler | Sonra |

**Bulmaca (2. aşama):** yarım grafik ve bazen bir haber; cevap Yükselir, Düşer ya da Emin değilim. Doğru cevap az oyun parası kazandırır (örnek: 100 TL), günlük sınır vardır (örnek: 20 soru), seri bonusu tavanlıdır, yanlışta kısa bekleme ve tek satırlık açıklama çıkar. Bakiye ne olursa olsun ödül verir.

**Lig (ayrıca konuşulacak):** davet koduyla grup, gerçek bakiyeden bağımsız 10.000'lik bakiye, belirli süre al-sat.

## Piyasa ve fiyat

- Fiyatları tek bir sunucu üretir; herkes aynı anda aynı fiyatı ve haberi görür.
- Piyasa 7/24 açıktır, fiyat 5-10 saniyede bir değişir. Grafik süreleri (1G, 1H, 1A) gerçek zamandır; geçmiş, açılıştan önce üretilir.
- 20 hayali şirketle başlanır (öneri: 5 sektör). Şirketler batmaz; uzun süre çok düşük kalabilir ya da çok yükselebilir. Bilançoyu haftada bir açıklarlar.
- Her şirketin yavaş değişen bir gerçek değeri vardır, fiyat onun etrafında dalgalanır. Haberin etkisi haber anında fiyata yansır: temelli haber (büyük sözleşme, bilanço) gerçek değeri kalıcı değiştirir, sonraki bir saatin yönü belirsizdir; yalnız uzun vadeli haber haftalarca sürer. Söylenti fiyatı hemen oynatır, en geç bir gün içinde doğrulanır ya da yalanlanır; yalanlanınca etkisi geri alınır.
- Haberler şablonlardan üretilir: olay türü, etki gücü, süre, şirket.
- Fiyat motoru tohumludur: aynı başlangıç sayısı aynı piyasayı üretir (test, ders senaryoları, bulmaca için).
- Fonlar iki türlüdür: oyundaki şirketlerin ortak sektörlerinden oluşan sektör fonları ve şirketlerden bağımsız, kendi fiyat grafiği olan 1-2 sakin fon (düşük riskli, yavaş yükselen para piyasası tipi ve biraz daha oynak ikinci bir fon); fiyatları günde bir güncellenir, risk değeri 1-7'dir (öneri).
- Fiyat etkisi (2. aşama): büyük emir, şirketin büyüklüğüne göre fiyatı geçici oynatır. Tek oyuncunun etkisine tavan konur, etki geçicidir, kısa sürede aynı hisseyi al-sat sınırlanır. Bilgisayar yönetimli "balina" oyuncular küçük şirketi şişirip boşaltır. Motor, bu hesabı baştan taşıyacak şekilde yazılır.

## Ekranlar ve akış

Uygulama ofiste açılır; ofis, seviyeye göre değişen tıklanabilir bir arka plandır (2D). Monitöre dokununca piyasa tam ekran açılır (geçiş en fazla yarım saniye).

- Ana sekmeler: Ofis, Eğitim, Profil ve ayarlar.
- Monitörün içi: Piyasa, Haber, Portföy (lig gelince dördüncü sekme). "← Ofis" ile geri dönülür.
- Hisse ekranı yalnızca fiyat, grafik ve AL/SAT içerir; sağ üstte o şirketin haberlerini açan Haber düğmesi bulunur. AL/SAT penceresinde eldeki adet yazar. Maliyet ve kâr Portföy'de durur.
- Giriş: kayıt olmadan oynanır, isteyen sonra Google ya da e-postayla hesap açar. Misafire silme uyarısı bir kez yapılır.
- İlk girişte 2 dakikalık tur ilk alımı yaptırır; dönen oyuncu "Sen yokken" özetini görür (öneri).

```
┌───────────────────────┐   ┌───────────────────────┐
│ ← Ofis    ₺100.000    │   │ ←             [Haber•]│
│ Portföy +%2,4         │   │ Anadolu Kanat         │
├───────────────────────┤   │ 42,10        ▲ %3,1   │
│ Anadolu Kanat  42,10  │   ├───────────────────────┤
│ ╱╲_╱‾         ▲ %3,1  │   │       (grafik)        │
│ Deniz Enerji   18,75  │   │ 1G  1H  1A  Tümü      │
│ ‾╲_╱╲         ▼ %1,4  │   ├───────────────────────┤
├───────────────────────┤   │  [  AL  ]  [  SAT  ]  │
│ Piyasa  Haber  Portföy│   └───────────────────────┘
└───────────────────────┘
```

## Dersler, seviye ve ofis

Öğrendikçe araçlar, başardıkça dünya açılır. Dersler Eğitim sekmesinde tamamlanma oranıyla durur, ilk karşılaşmada geçilebilir bir pop-up çıkar. Her ders: kısa anlatım, örnek, mini görev. Oyunda süresi kısaltılan konuların dersi "Unutma: gerçek hayatta" notuyla biter (örnek: bilançolar oyunda haftalık, gerçekte genellikle 3 ayda bir).

| Seviye (öneri) | Ofis | Dersler | Açılan | Sürüm |
| --- | --- | --- | --- | --- |
| 1. Stajyer | Ev masası | Al-sat, emir türleri, komisyon, parayı bölmek, fon ve risk değeri | Hisse, para piyasası ve hisse fonu | İlk |
| 2. Yatırımcı | Küçük ofis | Mum grafikleri, trend, destek-direnç, haber, tuzaklar, temettü | Zarar kes, temettü, sektör fonu | İlk |
| 3. Uzman | Büyük ofis | F/K, PD/DD, ortalama ve RSI, çeşitlendirme | Göstergeler, şirket değer tablosu | İlk |
| 4. Usta | Plaza | Açığa satış, kaldıraç, teminat, VİOP, halka arz, MACD | Açığa satış, vadeli sözleşme, halka arza katılım | 2. aşama |
| 5. Borsa kurdu | Plazanın üst katı | Opsiyon, varant, riskten korunma, manipülasyonu fark etme ve korunma | Opsiyon, varant | 2. aşama |

- Atlama şartı (öneri): portföy hedefi, orada bir süre kalma, parayı tek hisseye yığmama. Kazanılan unvan geri alınmaz.
- Büyük ofis haberi erken ya da fiyatı ucuz vermez; ofis rahatlık sağlar, kazanç sağlamaz.
- Kaldıraç yokken iflas neredeyse imkânsızdır, kalan parayla devam edilir. AL ekranında risk göstergesi ve büyük alımda "Emin misin?" uyarısı olur (öneri). Kaldıraçla gelen toparlanma, bulmaca üzerinden olur.
- Manipülasyon dersi "nasıl yapılır" değil "nasıl anlaşılır ve korunulur" üzerinedir ve "gerçekte suçtur" notuyla biter.

## Teknik yapı ve yayın

- Mobil uygulama: Flutter (Dart). Piyasa ve fiyat motoru: Python sunucu (öneri). Giriş: Firebase (öneri). Fiyat hesabı telefonda değil motorda yapılır, herkes aynı şeyi görür ve hile zorlaşır (liglerden önce hile öncelik değil).
- Önce Android, tutarsa iPhone.
- Google Play tek seferlik 25 dolar; yeni kişisel hesapta yayından önce 12 testçiyle 14 günlük kapalı test gerekir. Apple yılda 99 dolar. Kaynaklar: [Google Play](https://magora-systems.com/google-play-developer-account-cost/), [kapalı test](https://cybernews.com/tech/google-android-developer-verification-backlash/), [Apple](https://www.choicely.com/tutorials/how-much-does-it-cost-to-publish-an-app).

* Sürekli çalışma: motor çökerse son fiyatları, haberleri ve gerçek değerleri kaydeder, yeniden açılınca kaldığı yerden devam eder. Geliştirme sırasında kendi bilgisayarında çalışır. İlk sürümde sürekli açık sunucu yoktur: zamanlanmış bir görev (GitHub Actions) motoru günde birkaç kez çalıştırır, sonraki 12 saatin fiyat ve haberlerini dosya olarak ücretsiz dosya barındırmaya yükler; telefonlar dosyayı indirip saate göre gösterir, uygulama güncellemesi gerekmez. Fiyat etkisi ve lig gelince gerçek sunucuya geçilir.

## Başlamadan önce (geliştiricinin yapacakları)

- [ ] GitHub'da repo aç (öneri: public; adı geçici `borsa-oyunu`, oyun adı belli olunca değişir)
- [ ] Bilgisayara kur: Git, Python 3.12+, Flutter SDK, Android Studio, Claude Code; `flutter doctor` temiz çıksın
- [ ] Android telefonda geliştirici modunu ve USB hata ayıklamayı aç
- [ ] Flutter yazan arkadaşla iş bölümünü konuş (öneri: önce motor, ekranlar sonra)
- [ ] Repoyu klonla, bu dokümanı `docs/tasarim.md` olarak repoya koy, Claude Code'u repo klasöründe başlat

Mağaza hesabı (Google Play 25 dolar) ve ücretli sunucu (ayda 3-6 dolar) ilk sürümden sonra bakılır; ilk sürüm ücretsiz planla yapılır.

## Geliştirme fazları

Fazlar sırayla yapılır; her fazın sonunda çalışan, denenebilir bir şey olur.

1. **Kurulum.** Repo düzeni (`engine/`, `app/`, `docs/`), CLAUDE.md, test komutları. Bitti sayılır: boş motor ve boş uygulama derleniyor, testler çalışıyor.
2. **Fiyat motoru (Python).** Tohumlu ve deterministik; 20 şirket, 5 sektör; gerçek değer ve haber şablonları; sektör fonları ve 2 bağımsız fon; temettü; geçmiş üretimi; durumu kaydedip kaldığı yerden devam etme; ileride fiyat etkisini taşıyabilecek yapı. Bitti sayılır: aynı tohum aynı piyasayı üretir (test), 1 yıllık geçmiş çıkar, fiyat ve haber dosyaları yazılır.
3. **Yayın hattı.** GitHub Actions motoru günde birkaç kez çalıştırır, 12 saatlik dosyaları ücretsiz dosya barındırmaya yükler, durumu repoya yazar (60 gün hareketsizlik kuralı için). Bitti sayılır: dosyalar kendiliğinden yenileniyor.
4. **Flutter iskeleti.** Dikey ekran; ofis, monitör, Piyasa, Haber, Portföy sekmeleri; dosyaları indirip saate göre gösterme; internet yokken son veriyle devam. Bitti sayılır: telefonda canlı akan piyasa görünüyor.
5. **İşlem.** Al-sat, komisyon, zarar kes, portföy, fon ve temettü; kayıt telefonda tutulur.
6. **Haber ve eğitim.** Haber ekranı ve hisse sağ üstündeki Haber düğmesi; 1-3. seviye dersleri ve pop-up; seviye atlama ve ofis değişimi; sinyaller (söylentilerin 10'da 7'si doğrulanır).
7. **Hesap ve yayın.** Firebase girişi, ilerlemenin kaydı, "Sen yokken" özeti, 2 dakikalık tur; kapalı test (12 kişi, 14 gün) ve mağaza yayını.

Sonra: 2. aşama özellikleri; lig ile birlikte gerçek sunucuya geçiş.

## Claude Code için notlar (CLAUDE.md içeriği)

Claude Code bu bölümden repoda `CLAUDE.md` dosyasını oluşturur ve ilerledikçe günceller.

- Proje: kurgusal borsada oynayarak borsa öğreten dikey mobil oyun; tasarımın tamamı bu dokümandadır.
- Konuşma Türkçe; kod, yorum ve commit mesajları İngilizce (öneri).
- Gerçek şirket adı, yatırım tavsiyesi ve şans kutusu yok; mümkün olduğunca az kişisel veri.
- Fiyat hesabı yalnızca Python motorunda yapılır; telefon sadece hazır dosyayı okuyup gösterir.
- Motor tohumlu ve deterministik olmalı; her değişiklikte test yazılır ve çalıştırılır.
- Fiyat etkisi 2. aşamadır, ama motorun yapısı bunu sonradan eklemeye uygun kurulur.
- Açık kararlar için ayar dosyasında geçici değerler kullan (başlangıç parası 100.000 TL, komisyon binde 1); karar gerekirse sor.
- Fazlara sırayla git. Her faza başlamadan önce kısa bir plan yaz ve onay iste.

## Değerlendirilen yollar

Gerçek BIST verisi lisans ister ve sonucu yavaş gösterir, elendi. Gerçek ve kurgusal birlikte, tek kişi için bitmeme riski taşır, elendi. Seçilen yol kurgusal ve ortak piyasadır. Benzer uygulamalar: [Borsa Oyunu: Sanal Borsa Ligi](https://apps.apple.com/cy/app/borsa-oyunu-sanal-borsa-ligi/id6765622371?l=tr), [Trading Sim](https://play.google.com/store/apps/details?id=com.coddykit.tradingsim&hl=en_US). Ayırt edici yanlar: tuzak dersleri, büyüyen ofis, fiyat etkisi ve ileride arkadaş ligi.

## Açık kararlar

- [ ] Oyunun adı
- [ ] Başlangıç parası ve para birimi
- [ ] Komisyon oranı
- [ ] Unvanlar ve seviye atlama rakamları
- [x] Seviyeyle monitöre yeni özellik (iki grafik yan yana gibi) eklenecek mi?
- [ ] Lig süresi, sıralama ve kuralları; ana bakiye ile lig ayrımı
