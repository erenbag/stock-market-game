# Faz 6a: Haber modeli (motor) — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Durum: Taslak (2026-12-23), kullanıcı onayı bekliyor.** Onaydan önce ürün kodu yazılmaz. Faz 6 uygulama işinden **önce**, ayrı PR'larla birleşir.

**Goal:** Haberin etkisi haber anında fiyata yansısın. Hızlı okuyan küçük bir üstünlük elde etsin, yarım saat sonra gelen haberin kendisinden bir şey kazanamasın. Söylentiler kısa sürede doğrulansın ya da yalanlansın; yalnız uzun vadeli haberler haftalarca etkili olsun.

**Architecture:**
- Yeni model, eskisinin yanında ayrı dosyadadır (`news_v2.py`). Motor belirli bir andan (**geçiş anı**) sonra yenisini kullanır; o ana kadar üretilen fiyatlar bayt bayt aynı kalır.
- Bütün olaylar ve süren etkileri tohum ile zamanın saf fonksiyonudur. Motor geriye 21 gün, ileriye 3 saat (sızıntı en çok 2 saat + saat yuvarlaması) bakarak onları yeniden hesaplar; durum dosyasına bekleyen etki yazılmaz.
- `schema_version` 1 kalır, piyasa sıfırlanmaz (`genesis --force` yok).

**Tech Stack:** Python 3.12, mevcut bağımlılıklar. Yeni paket yok.

**Spec:** `docs/tasarim.md` (Piyasa ve fiyat); `docs/gereksinimler.md` FR-02, 09, 10, 18, 19, NFR-06; ADR-0004, 0006; `docs/runbook.md` 7 ve 12. Kaynak: kullanıcının Faz 6 Karar 4 yanıtı.

## Kapsam

- **Dışında:** haber ekranı ve ARB'ye aktarma (Faz 6, Görev 2 ve 12), anlık bildirim (ilk sürümde yok), oyuncu emrinin fiyata etkisi (2. aşama), lig kuralları (#21).
- `config/game.json` değişmez. `signal_accuracy` (0,7) artık tam olarak "söylentilerin doğrulanma oranı"dır.

## Global Constraints

- Aynı tohum aynı piyasayı verir. Fiyat yolu, üretimin hangi pencerelere bölündüğüne bağlı değildir.
- Yayımlanmış hiçbir tick değişmez.
- Etki gücü, söylentinin doğruluğu, sızıntı ve sahte hareket hiçbir dosyaya, günlüğe ya da hata mesajına yazılmaz.
- Motor görünen metin üretmez; `text_tr` yalnız uygulama metninin kaynağıdır.
- **Dondurulan girdiler.** Yayına giren bir model sürümünde şunlar değişmez: sabitleri, şablonlarının kimliği, yönü, sayısı ve sırası, söylentinin doğruluk oranı, bilanço takvimi ve sürpriz formülü, evrendeki şirketler, `vol_class` ve sektör üyeliği. Geriye bakış bunlarla geçmişi yeniden hesaplar; biri değişirse bekleyen sonuçlar döner, fiyat sıçrar, drill bozulur. `text_tr` değişebilir. Ayar değişikliği **yeni model sürümü ve yeni geçiş anı** ister (Durum bölümü).
- Test-önce, RED kanıtı, elle yazılmış beklenen değerler; kapsama ≥ %96. Commit mesajları İngilizce.

## Review Focus

1. **Pencere sınırına denk gelen etki.** Haberden sonraki dalgalanma, 21 günlük etki, sızıntı ya da söylenti sonucu iki `advance` arasında kalır. Tek parça ve bölünmüş üretim aynı çıkmalıdır. → Görev 3.
2. **Geçiş anı yanlış seçilir.** Durum o anı çoktan geçmiştir ya da yayımlanmış tick farklı üretilir. Motor yazmadan durmalıdır (çıkış 3). → Görev 4.
3. **Kesin kazanç yolu.** Haberden sonra yön görünür biçimde sürerse, söylentinin beklenen değeri sıfır olmazsa ya da düşen hisse hep toparlarsa oyuncu risksiz kazanır. → Görev 5.
4. **Gizli bilgi sızar.** → Görev 2 ve 4.
5. **Eski yedekten dönme, geçiş anını aşar.** Drill yeşil kalmalıdır. → Görev 4.

---

## Kullanıcının isteği ve değerlendirme

| İstek | Değerlendirme | Plan |
| --- | --- | --- |
| En büyük etki haber anında | Doğru. Bugün haber anında fiyat hiç kımıldamıyor, etkinin yarısı 2 günde geliyor | Etkinin yaklaşık %90'ı haberin ilk tick'inde (10 sn) |
| Toplam %20'lik haberin %10'u anında, kalanı kısa sürede | **Olduğu gibi yapılamaz.** Kalan yarının geleceği kesinse haberden sonra almak kesin kazançtır. Ölçtük: 10 saniyede alan ayda ortanca **+%40**, bugünkünden de fazla | Kalanın yönü belirsizdir: haber büyüyebilir de sönebilir de. %11 düşüşle başlayan skandal bir saat sonra 10'da 8 olasılıkla %6-18 düşüştedir; %20'yi geçmesi yaklaşık 20'de birdir |
| Yarım saat sonra gelene az şey kalsın | Doğru | 30 dakika sonra beklenen ek kazanç sıfır; komisyon yüzünden sık işlem zarar yazar |
| Haberden önce fiyat kımıldasın | Doğru, ama her haberde olursa grafik kesin işaret olur | Haberlerin dörtte biri 30-120 dakika önceden hafifçe sızar (sınıf 2'de %0,2-0,8). Sızıntının boyu haberin büyüklüğünü ele vermez ve aynı boyda sahte hareketler vardır: **ipucudur, işaret değildir**; çoğu günlük dalgalanmanın içinde kaybolur |
| Yalan haber dakikalar içinde sıfırlansın | Doğru | Yalanlama gelince etki o tick'te geri alınır; yalanlamanın kendisi söylentiden 10 dakika - 24 saat sonra gelir (Karar 2) |
| Uzun vadeli haber ayrı | Doğru; ekranı izleyemeyen oyuncuya da yol açar | `long_term`: 21 gün süren, belirsiz, küçük üstünlüklü etki |
| 30 günlük haber görünmesin | Doğru | Uygulama 7 gün gösterir, uzun vadeli haberi 21 gün (Karar 3) |

## Model

Fiyat = gerçek değer + eski söylenti artığı + gürültü (hepsi log). Bütün değer değişimleri fiyata aynı adımda tam yansır; yalnız gürültü geri çekilir (yarı ömür 2 gün).

`A` = olayın işaretli gücü (log) × risk sınıfı çarpanı (sınıf 1: 0,7; 2: 1,0; 3: 1,25). `Δ` = olaydan beri geçen süre.

| Tür (`kind`) | Pay / sıklık | Güç | Haber anı | Sonrası |
| --- | --- | --- | --- | --- |
| `fundamental` | şirket haberinin %40,5'i | 0,015-0,055 | `A` | dalgalanma: ort. 0,10·A, sapma 0,45·\|A\| |
| `major` (yeni) | %1,5; piyasada haftada yaklaşık 1 | 0,10-0,20 | `A` | aynı |
| `long_term` (yeni) | %8 | 0,02-0,05 | `A` | aynı + 21 günde doğrusal ort. 0,40·A, sapma 0,60·\|A\| |
| `rumor` | %50 | 0,03-0,07 | 0,7·A | ort. 0, sapma 0,15·\|0,7·A\| |
| `rumor_confirmed` (yeni) | söylentinin 10'da 7'si | — | +0,3·A | ort. 0, sapma 0,15·\|sıçrama\| |
| `rumor_denied` (yeni) | 10'da 3'ü | — | −0,7·A | aynı |
| `sector` | sektör başına günde 0,2 | 0,01-0,03 | üyelerin hepsinde `A` | `fundamental` gibi, her üyede ayrı |
| bilanço (`corporate.json`) | haftalık | 0,25 × sürpriz (değişmez) × çarpan | `A` | `fundamental` gibi |

Şirket başına sıklık günde 0,5'tir (bugünkü gibi). Takip haberleriyle piyasada günde yaklaşık 16 haber çıkar.

**Formüller**

- Dalgalanma profili (`decay`): `f(Δ) = (1 − 0,5^(Δ/5 dk)) / (1 − 0,5^(60/5))`, 60 dakikada 1'e ulaşır ve biter.
- Adımın payı: `artış = ort · (f(Δ₂) − f(Δ₁)) + sapma · √(f(Δ₂) − f(Δ₁)) · z`. Artışlar bağımsızdır; ilk dakikaların yönü sonrasını söylemez. Bu yüzden "yükseliyor, atla" kuralı kazandırmaz.
- Aynı adımda süren bütün etkilerin varyansı toplanır, tek `z` çekilir: akış `a|<şirket>`, zaman = tick.
- Söylenti sonucu: bekleme `10 dk × 144^u`, 10 sn'ye yuvarlanır (10 dakika - 24 saat, ortanca 2 saat). Beklenen değer sıfırdır: `0,7 × 0,3A − 0,3 × 0,7A = 0`.
- Sızıntı (`fundamental`, `major`, `long_term`): %25 olasılık, 30-120 dakika önce başlar, doğrusaldır. Boyu `L = 0,15 × (0,015 + u·0,04) × çarpan`, işareti `A`'nınki; `u` haberin gücünden bağımsız çekilir. Haber anı `A − L` olur. Büyük haberin sızıntısı da böylece sahte hareketle aynı aralıktadır.
- Sahte hareket: şirket başına günde 0,15; boyu sızıntıyla aynı dağılımdan, yönü yazı tura, 30-120 dakika doğrusal, yalnız gürültüye eklenir ve onunla birlikte söner. Haberi yoktur.
- Adım: `boşluk' = (logP − logV − söylenti)·a + gürültü + sahte`; `V' = V + sürüklenme + değer gürültüsü + artışlar`; `P' = V' + söylenti' + boşluk'`; `a = e^(−ln2/2 · gün)`.
- Süreler ve anlar 10 sn'ye aşağı yuvarlanır. Bir şirkette süren etkiler `(başlangıç, bitiş, ort, sapma)` sırasıyla toplanır; kayan nokta sonucu böylece önbelleğe bağlı olmaz.
- Taban oynaklık: değer gürültüsü yıllık 0,36·m (0,25'ti), fiyat gürültüsünün durağan sapması 0,005·m (0,04'tü).

**Gürültü neden bu kadar küçük?** Haberler anında işleyince, habersiz düşüşün geri çekilen kısmı yalnız gürültüdür ve oyuncu haber saatlerini çıkarıp onu görebilir. "Habersiz düşeni al" kuralı 0,02 gürültüyle ayda beklemekten yaklaşık 5-8 puan fazla kazandırıyordu (ilk taslağın açığı, bağımsız incelemede bulundu). Hareketi artık geri çekilmeyen **değer gürültüsü** taşır: grafik habersiz günde de oynar (günlük sapma sınıf 1/2/3'te %1,2 / 2,0 / 3,1), ama düşenin geri döneceği sözü yoktur.

| Gürültü / değer oynaklığı | En iyi habersiz-düşen kuralı (ortanca / ort.) | 5 hisse tutan | Aynı sınıfa göre brüt üstünlük | Yıllık oynaklık 1/2/3 |
| --- | --- | --- | --- | --- |
| 0,02 / 0,30 | +9,2 / +8,9 | +0,8 / +1,9 | +7,5 | 59 / 88 / 117 |
| 0,01 / 0,30 | +1,7 / +2,6 | +0,8 / +1,9 | +1,4 | 57 / 84 / 110 |
| 0,01 / 0,36 | +2,4 / +2,6 | +0,5 / +2,0 | +2,2 | 58 / 86 / 115 |
| **0,005 / 0,36** | **+1,7 / +1,9** | +0,5 / +2,0 | +0,8 | 58 / 85 / 113 |

60 tohum × 120 gün, saatlik kapanış. Denenenler: 1, 3, 7 günlük geriye bakış; 1 ve 3 günde bir; 1, 3, 5 hisse; yükselenler; üç ayrı üstel süzgeç; her risk sınıfı ayrı ayrı (toplam 36 kural; "en iyi", sınıf 3'e özgü kural dışındakilerdendir). Seçilen değerde en iyi kural (1 günün habersiz düşeni, 3 günde bir, 5 hisse) bekleyeni ortancada 1,2 puan geçer, ortalamada geçmez; brüt üstünlüğü 0,8 ± 0,6'dır ve sıfırdan ayırt edilemez. Sınıf 3'e özgü kural kendi sınıfını tutmaktan iyi değildir (+2,0 / +3,1'e karşı +1,9 / +4,5).

**Sabitlerin yeri:** `news_v2.py`'deki dondurulmuş `NewsModel` nesnesi (sürüm numarası, bütün sabitler, `accuracy=0.7`). Şablonlar `news_templates_v2.json`'dadır; sonraki sürüm kendi dosyasını getirir. Uygulama kullanmadığı için `config/game.json`'a girmez.

## Ölçüm

60 deneme tohumu × 120 gün (30 gün ısınma), 10 saniyelik adım, komisyon dahil. Oyuncu kuralları en çok 4 pozisyon, her biri portföyün dörtte biri. "Haber" = olumlu `fundamental`, `major`, `long_term` ve sektör haberi; oyuncunun **bütün gün** ekran başında olduğu varsayılır. Aynı formüller motorun deneme kopyasında da çalıştırıldı (24 tohum × 46 gün, dakikalık adım); sıçramalar ve oynaklık bu ölçümle uyuştu. Motorun tam test takımı, durum göçü, drill ve komut korumaları denenmedi; onlar görevlerin işidir.

**Alma gecikmesine göre 30 günlük getiri, ortanca / ortalama (%)**

| Haberden sonra alma | Bugün, 3 gün tut (ortanca) | Yeni, 30 dk tut | Yeni, 3 saat tut | Yeni, 1 gün tut | Yeni, 3 gün tut |
| --- | --- | --- | --- | --- | --- |
| 10 saniye | +31,9 | +3,1 / +3,3 | +3,4 / +3,7 | +5,0 / +4,9 | +4,0 / +4,6 |
| 1 dakika | +31,8 | +2,7 / +2,4 | +2,8 / +2,8 | +3,9 / +4,1 | +3,8 / +4,2 |
| 10 dakika | +31,4 | −2,3 / −2,3 | −1,9 / −1,9 | +0,4 / +0,4 | +2,0 / +2,3 |
| 30 dakika | +32,1 | −4,2 / −4,1 | −4,1 / −4,0 | −1,9 / −1,2 | +1,1 / +1,6 |
| 1 saat | +31,5 | −4,4 / −4,3 | −4,4 / −4,3 | −2,4 / −1,4 | +0,8 / +1,5 |
| 3 saat | +30,4 | −4,3 / −4,4 | −4,1 / −4,1 | −1,4 / −1,3 | +0,9 / +1,6 |

Karşılaştırma, aynı 60 tohumda bekleyen: rastgele 5 hisse **+2,3 / +3,4** (p10/p90: −10,8 / +18,6); bütün sınıf 1 +0,6 / +1,1, sınıf 2 +3,3 / +3,4, sınıf 3 +1,9 / +4,5.

**Yayımlanan veriyle uygulanabilen kuralların taraması.** 100'e yakın kural denendi: haber, söylenti, doğrulama, yalanlama, bilanço, büyük haber, sebepsiz sert hareket (3-5 sapma), düşen/yükselen (1-30 gün), habersiz düşen, RSI, ortalama, tepe/dip, F/K, PD/DD, sektör ve kötü haberden kaçınma. Alma-gecikmesi dışındaki en iyilerle birlikte ilk on:

| Kural | 30 gün, ortanca / ort. (p10 / p90) | Üstünlük, komisyonsuz |
| --- | --- | --- |
| 1. İyi haberi 10 sn'de al, 1 gün tut | +5,0 / +4,9 (−6,8 / +17,4) | işlem başına +0,32 ± 0,03 |
| 2. Haber ve bilançonun hepsini 10 sn'de al, 3 saat tut | +4,0 / +4,5 (−3,1 / +12,9) | işlem başına +0,28 ± 0,01 |
| 3. Uzun vadeli iyi haberi 10 sn'de al, 21 gün tut | +3,1 / +3,5 (−10,1 / +17,7) | işlem başına +1,2 ± 0,4 |
| 4. Süren uzun vadeli iyi haberi olan 5 hisse, günlük | +2,0 / +3,7 (−11,0 / +21,2) | ayda +1,1 ± 0,6 |
| 5. Sınıf 3'te habersiz düşen 3 hisse, günlük | +2,0 / +3,1 (−19,4 / +27,4) | ayda −0,4 ± 0,6 |
| 6. İyi haberi 10 dakikada al, 3 gün tut | +2,0 / +2,3 (−10,2 / +15,6) | işlem başına +0,12 ± 0,05 |
| 7. RSI'si en yüksek 4 hisse, günlük | +1,9 / +3,0 (−14,2 / +21,9) | ayda +1,3 ± 0,7 |
| 8. 7 günde en çok yükselen 4 hisse, 3 günde bir | +1,8 / +2,2 (−14,3 / +18,5) | ayda +0,2 ± 0,7 |
| 9. Büyük iyi habere bütün parayla gir, 3 saat tut | +1,7 / +3,6 (−7,2 / +17,1) | işlem başına +1,6 ± 0,2 |
| 10. 30 günde en çok yükselen 4 hisse, 3 günde bir | +1,7 / +3,1 (−14,6 / +20,1) | ayda +0,4 ± 0,7 |

Üstünlük, aynı risk sınıfının ortalamasına göredir; ± standart hatadır. Gidiş dönüş komisyonu %0,20'dir. Bekleyeni ayda 1 puandan çok geçen tek davranış, bütün gün ekran başında haberi ilk dakikada almaktır. Saniyelik tepki isteyen bu üstünlük tasarımın istediği reflekstir.

| Diğer kurallar | Ortanca / ort. |
| --- | --- |
| Günde 4 kez bakıp yeni iyi haberi alan, 3 gün tutan (bugün +30,4) | +0,4 / +1,3 |
| Olumlu söylentiyi 1 dakikada alan: 1 gün / sonuca kadar | −2,5 / −1,6; −3,1 / −3,3 |
| Doğrulamayı / yalanlamayı 1 dakikada izleyen, 1 gün | −1,2 / −0,9; −1,4 / −0,9 |
| İyi bilançoyu 1 dakikada alan, 3 gün (bugün +18,6) | +1,6 / +1,9 |
| 3 günde habersiz en çok düşen 4 hisse: günlük / 3 günde bir | −1,4 / 0,0; +0,2 / +0,9 |
| En düşük F/K / PD/DD, 3 günde bir | +0,9 / +1,9; +0,8 / +1,6 |
| Sebepsiz sert yükselişi (4 sapma, 1 saat) alan, 3 saat | −0,9 / −0,3 |

**Haberin etkisi, yönüne göre ortalama (%)**

| Tür | İlk tick | 1 dk | 10 dk | 30 dk | 1 saat | 1 gün |
| --- | --- | --- | --- | --- | --- | --- |
| Bugün `fundamental` | 0,0 | 0,0 | 0,0 | 0,0 | 0,1 | 1,9 |
| `major` | 14,0 | 14,2 | 14,9 | 15,2 | 15,2 | 15,2 |
| `sector` | 1,89 | 1,92 | 2,03 | 2,07 | 2,08 | 2,11 |
| Bilanço | 2,81 | 2,84 | 3,01 | 3,08 | 3,08 | 3,05 |
| `rumor` | 3,30 | 3,30 | 3,30 | 3,30 | 3,29 | 3,27 |

`major` sıçraması p5/p50/p95: 7,8 / 13,5 / 21,5.

| Piyasa | Bugün | Yeni |
| --- | --- | --- |
| Yıllık oynaklık, günlük değişimden (sınıf 1/2/3) | 50 / 69 / 101 | 58 / 85 / 111 |
| Yıllık oynaklık, 30 günlük değişimden | 76 / 79 / 87 | 59 / 87 / 113 |
| Bir hissenin %5 / %10 / %20'den çok oynadığı gün | %16,5 / 1,5 / 0,0 | %18,5 / 3,5 / 0,3 |
| Sektör fonunun günlük sapması | %2,0 | %2,4 |
| İyi sektör haberinden sonraki NAV'dan alıp 3 gün tutma (brüt) | +2,5 | +0,5 |
| %5 zarar kesin kayması: ortalama / p90 / p99 / en çok | 0,02 / 0,05 / 0,10 / 0,16 | 0,69 / 2,0 / 6,8 / 18,7 |

Okuma:

- **Hedefler tutuyor.** 10 saniyede alanın üstünlüğü ayda en çok 2-3 puan; 10 dakikadan sonra yok. Geç kalıp sık alıp satan, komisyon yüzünden bekleyenden geri kalır. Günde birkaç kez bakıp haber kovalayan da bekleyenden yaklaşık 2 puan geridedir. Haberi kaçırıp bekleyen bir şey kaybetmez.
- **Risk sınıfları anlam kazanıyor.** Bugün üç sınıfın aylık oynaklığı neredeyse aynı.
- **Bedeli:** tek günde %10'dan çok oynayan hisse sayısı 2,3 katına çıkar (20 hissede yaklaşık 1,4 günde bir). Zarar kes haberde tetiğin belirgin altından satabilir. Bu gerçekçidir ve derste anlatılır.
- **Sınırlar:** basit kurallar denendi; daha akıllı bir kural biraz daha iyi sonuç verebilir. İlk onun sırası şansa da bağlıdır (60 tohumda ortalamanın hatası 1-3 puan).
- **Sızıntı artık boyundan tanınmaz.** Sebepsiz 4 sapmalık yükselişi alıp 3 saat tutmak işlem başına +%0,15 bırakır, komisyon %0,20'dir. 5 sapmalıkta +%0,46 ± 0,19'dur, ama bütün piyasada 100 günde bir görülür. İlk taslakta sızıntı haberle orantılıydı ve bu +%6,8'di.

## Yayımlanan veri

`news.json` satırına yalnız takip haberlerinde **isteğe bağlı** `follow_up_of` (ilk haberin `id`'si) eklenir:

```json
{"id":"1798780730000-SFBT-rumor_confirmed_documents","time_ms":1798780730000,"kind":"rumor_confirmed",
 "template_id":"rumor_confirmed_documents","company_id":"SFBT","sector_id":null,
 "params":{"company":"SFBT"},"follow_up_of":"1798774910000-SFBT-rumor_new_invention"}
```

- **Geriye uyum:** uygulama 0.3.0'ın `NewsItem.fromJson`'u bilinmeyen alanı yok sayar, her `kind` metnini kabul eder ve haberi ekranda göstermez. Şema v2 gerekmez.
- **Söylentinin kendisine hiçbir işaret konmaz.** Sonucun bekleyip beklemediği de yazılmaz.
- **Kabul edilmiş sınır (ADR-0006):** dosya 12-18 saatlik geleceği taşır; ham dosyayı açan biri takip haberini de, fiyatı da görebilir. Yeni bir açık değildir; ligden önce çözülmesi gereken iş olarak kalır.

**Yeni şablonlar** (20 eski şablon aynı metinle taşınır; toplam 32). ARB anahtarı Faz 6'daki kuralla: `news` + PascalCase.

| `template_id` | Tür, yön | `text_tr` |
| --- | --- | --- |
| `accounting_scandal` | major, olumsuz | {company} hesaplarında büyük bir usulsüzlük ortaya çıktı. |
| `license_revoked` | major, olumsuz | {company} ana ürününün satış iznini kaybetti. |
| `merger_offer` | major, olumlu | {company} için resmi satın alma teklifi geldi. |
| `breakthrough` | major, olumlu | {company} sektörü değiştirecek bir buluşu resmen duyurdu. |
| `new_factory` | long_term, olumlu | {company} yeni bir fabrika kuruyor, üretim aylar içinde artacak. |
| `research_program` | long_term, olumlu | {company} uzun soluklu bir araştırma programı başlattı. |
| `strong_rival` | long_term, olumsuz | {company} karşısında güçlü bir rakip pazara girdi. |
| `aging_products` | long_term, olumsuz | {company} ürünleri eskiyor, müşteriler yavaş yavaş azalıyor. |
| `rumor_confirmed_company` | rumor_confirmed | {company} söylentiyi doğruladı. |
| `rumor_confirmed_documents` | rumor_confirmed | {company} hakkındaki söylenti belgelerle doğrulandı. |
| `rumor_denied_company` | rumor_denied | {company} söylentiyi yalanladı. |
| `rumor_denied_source` | rumor_denied | {company} hakkındaki söylentinin asılsız olduğu ortaya çıktı. |

## Durum, geçiş ve geri yükleme

- **Durum v3** = v2 + `news_models: [[sürüm, from_ms], ...]` (artan). Boş liste: geçiş olmadı. Durum bir geçiş anını **geçince** (`t_ms > from_ms`) o satır yazılır ve artık değişmez. v2 okunur (boş sayılır) ve sonraki `advance`'te v3 yazılır; v1 yine reddedilir.
- **Kod** `MODELS: dict[int, NewsModel]` ve `LIVE_SCHEDULE: tuple[tuple[int, int], ...]` taşır. İlk PR'da çizelge boştur (model uykuda), ikinci PR'da tek satır eklenir. Yeni `genesis`, piyasanın geçmişinin **başladığı anı** yazar; 0 yazılmaz, yoksa başlangıçtan önceki söylentilerin yalanlaması gelirdi.
- **Sonradan ayar:** sabit değişikliği `NewsModel(3, …)` ve yeni bir çizelge satırıdır. Eski sürümün sabitleri kodda kalır: başlamış etkiler ve bekleyen söylentiler kendi sürümüyle biter, drill eski durumlardan çalışır. Denemede iki geçişli koşu, bölünmüş ve tek parça üretimde aynı çıktı. İkinci geçiş, ondan önceki son 2 saatin sızıntılarını değiştirebilir; bu yüzden her yeni geçiş anı yayımlanmış son andan en az 2 saat ileride olmalıdır (48 saat kuralı bunu kapsar).
- **Sınır kuralı:** zamanı ≤ geçiş anı olan olaylar ve adımlar önceki modeldir. Durumun zamanı geçiş anına **eşitse** boş kayıt geçerlidir. `t_ms > from_ms` olup kaydın eksik olması çıkış 3'tür. Sızıntı ve sahte hareket yalnız başlangıçları geçişten sonraysa vardır.
- **Süren eski etkiler** kesilmez. Durumdaki değer-fiyat farkı 2 günlük, söylenti artığı 1,5 günlük yarı ömürle söner; fiyatta sıçrama olmaz. Bu birkaç günde eski haberlerin kazancı da azalarak sürer. Geçişten önceki söylentilere takip haberi gelmez.
- **Drill** geçiş süresince yeşil kalır: kod bütün modelleri içerir, eski durumdan yeniden üretim geçiş anında kendiliğinden yeni modele geçer.
- **Yayın durumun önündeyse** motor pencereleri yeniden üretir. Yeni koruma: yeniden üretilen fiyatlar yayımlanmışından farklıysa ilk dosya yazılmadan çıkış 3. Açılmış JSON karşılaştırılır, sıkıştırılmış baytlar değil; zlib sürümü değişince yayın durmaz.
- **Eski çalışmayı yeniden başlatmak yasaktır.** GitHub "Re-run" o çalışmanın eski commit'ini kullanır; geçiş anına yakın bir yeniden çalıştırma, geçişten sonrasını eski modelle üretir ve sonraki bütün çalışmalar çıkış 3 verir. Her zaman `gh workflow run publish.yml --ref main`. Olduysa kurtarma: çizelgedeki anı, durumun zamanından ve yayımlanmış son andan ileri alan bir PR.
- **Geri dönüş.** Geçişten önce: çizelge satırı ileri alınır ya da silinir; veri değişmemiştir. Geçişten sonra eski modele dönülmez, düzeltme yeni bir sürüm ve geçiş anıyla ileri doğru yapılır. Eski kod v3 durumunu reddeder; bu yüzden ilk PR geri alınmaz (`git revert` yayını durdurur).
- **Temizlik:** eski model ve şablonlar, geçişten en az 60 gün sonra ayrı bir işle silinir (drill en çok 200 commit, yaklaşık 50 gün geriye gider).

## Alan denetimi

| Konu | Bulgu | Çözüm |
| --- | --- | --- |
| Haberin tick'i | Haber, fiyatının değiştiği tick'ten önce görünürse eski fiyattan alınabilir | Haber anı 10 sn ızgarasındadır; o tick'in fiyatı sıçramayı içerir (Görev 3 testi) |
| Zarar kes (Faz 5) | Çevrimiçi satış ilk tick'in fiyatındandır, sıçramada tetiğin altındadır. Tick'ler silindikten sonra (2 gün) mum kuralı `min(açılış, tetik)` kullanır; bu artık çevrimiçinden **iyi** fiyat verir | Tam mumda `min(açılış, tetik, kapanış)` (Faz 6, Görev 18). Metin ve ders de Faz 6'da |
| Fon emri (Faz 5) | Sektör haberi NAV'a aynı gün girer | Sonraki NAV kuralı yeterli; fonda haber kazancı kalmaz |
| Bilanço sırası | Bilanço rakamı eski değerden hesaplanır, etki sonra uygulanır | Sıra korunur; takvim oyuncuya açıktır, yön değildir |
| Temettü | Hak düşüşü ile haber aynı adımda olabilir | Olaylar bugünkü gibi zaman, sonra kimlik sırasıyla uygulanır |
| Seviyeler (Faz 6) | Dağılım değişti | Yeniden ölçüldü; rakamlar aynı kalır (Faz 6 planı) |
| Lig (#21) | Sürekli çevrimiçi olmanın üstünlüğü küçük ama sıfır değil. Ham dosyadaki gelecek (ADR-0006) daha değerli oldu: sıçrama anında, söylenti sonuçlarının çoğu 12 saat içinde | #21'e ölçüm tablosu ve "ligden önce gelecek verisi gizlenmeli" notu |
| Sınıf 3 hisseler | Log sürüklenme bütün sınıflarda aynı olduğu için oynaklık ortalama getiriyi yükseltir (sınıf 3 yaklaşık +4,5, sınıf 1 +1,1; ortancalar +1,9 ve +0,6) | Risk primi olarak kabul edilir; p10 −18'dir. #21'e not |
| Taban fiyat (%2) | Sınıf 3 hisse yıllar içinde tabana değebilir (inceleme tahmini 3 yılda %4) | Backlog'a iş |
| Bulmaca (2. aşama) | "Haber çıktı, fiyat ne olur?" sorusunun yanıtı artık belirsiz | #20'ye not |

## Görevler

Sıra: 1 → 2 → 3 → 4 → 5 (PR 1: `phase-6a-news-model`), sonra 6 (PR 2). Aynı dosyalara dokundukları için paralel yürümezler.

### Task 1: Etki profilleri ve fiyat adımı

**Files:** Modify `engine/market_engine/model.py`; Create `engine/market_engine/news_v2.py`; Test `engine/tests/test_model.py`, `engine/tests/test_news_v2.py`.

**Interfaces — Produces:**
```python
# news_v2.py
@dataclass(frozen=True)
class Effect:              # contribution on (start_ms, end_ms]
    start_ms: int; end_ms: int
    mean: float; sd: float
    shape: str             # "linear" | "decay"
    price_only: bool = False
    def part(self, t_ms: int) -> float: ...   # 0..1, share reached at t_ms
# model.py
def params_v2(company: Company, value_vol: float, noise_std: float) -> ModelParams
def step_v2(state, params, dt_days, z_value, z_price,
            moved=0.0, price_only=0.0, impact=0.0) -> CompanyState
def apply_jump(state, params, log_change) -> CompanyState   # value and price, floor kept
```

- [ ] Başarısız testler:
  - `decay`, 60 dakika: 0, 1, 5, 10, 30, 60, 90. dakikada 0,0; 0,129481; 0,500122; 0,750183; 0,984615; 1,0; 1,0 (±1e-6).
  - `linear`, 21 gün: 0, 7, 21, 30. günde 0; 1/3; 1; 1.
  - `value_vol` 0,36, `noise_std` 0,005; sınıf 2 şirket, değer 100, fiyat 101, söylenti 0: 1 gün → fiyat 100,722631; 2 gün → 100,531802; 2 gün ve `z_value` 1 → değer 102,734434, fiyat 103,246828; 2 gün ve `z_price` 1 → fiyat 100,968062; 2 gün ve `moved` 0,05 → değer 105,161678, fiyat 105,686178 (±1e-6).
  - Söylenti artığı 0,10, 1,5 gün → 0,05, fiyat 99,670815.
  - `apply_jump(−0,12)` → değer 88,692044, fiyat 89,578964. Çok büyük düşüş tabanda durur.
  - Bir adım ile aynı süreyi bölen iki gürültüsüz adım aynı sonucu verir (±1e-9).
- [ ] Uygula. `test_golden.py` değişmeden geçer. Commit: `feat(engine): effect profiles and price step for the new news model`.

### Task 2: Olay üretimi, takip haberleri, şablonlar

**Files:** Create `news_templates_v2.json`; Modify `news_v2.py`, `news.py` (`NewsEvent.follow_up_of: str | None = None`), `publish.py` (`news_public`), `pyproject.toml` (paket verisi yalnız adla listeleniyorsa); Test `test_news_v2.py`, `test_publish.py`.

**Interfaces — Produces:**
```python
@dataclass(frozen=True)
class NewsModel:                              # every constant of one version, frozen once live
    version: int
    accuracy: float = 0.7
    ...                                       # rates, shares, strengths, factors, profiles
    def factor(self, c: Company) -> float: ...
MODELS: dict[int, NewsModel] = {2: NewsModel(2)}
LIVE_SCHEDULE: tuple[tuple[int, int], ...] = ()   # (version, from_ms), ascending
@dataclass(frozen=True)
class Hour:
    news: tuple[NewsEvent, ...]               # first items and their follow-ups (any later time)
    effects: tuple[tuple[str, Effect], ...]   # (company id, effect)
def events_of_hour(u: Universe, rng: Rng, hour_ms: int, model: NewsModel,
                   from_ms: int, until_ms: int | None = None) -> Hour   # first items in (from_ms, until_ms]
def earnings_effects(model: NewsModel, c: Company, rng: Rng, week_index: int) -> list[Effect]
```

- `NewsEvent.effect` = haber anındaki sıçrama. Şirket haberinde çarpan ve sızıntı düşülmüş hâlidir, sektörde çarpansızdır.
- **RNG akışları**, hepsi saat başıyla (`n` + sürüm; dizin → anlam):
  - `n2|<şirket ya da sektör>`: 0 olay var mı (`u < sıklık/24`), 1 şablon, 2 güç, 3 an.
  - `n2-kind|c`: 0 tür. `n2-leak|c`: 0 var mı, 1 süre, 2 boy. `n2-resolve|c`: 0 doğru mu (`u < accuracy`), 1 bekleme, 2 şablon. `n2-false|c`: 0 var mı, 1 boy, 2 yön (`u < 0,5` artı), 3 an, 4 süre. Dalgalanma `a|c`, zaman = tick.
- **Tür kesme sırası (birikimli):** `major` 0,015 → `long_term` 0,095 → `fundamental` 0,50 → `rumor` 1,0.
- **Şablon:** o türün şablonları dosyadaki sırayla; dizin `min(⌊u·n⌋, n−1)`. İşaret şablonun `direction`'ından gelir; takip haberinde ilk söylentinin işaretinden (şablonun `direction` alanı yalnız bilgidir).
- **Güç** `alt + u·(üst − alt)`; **an** `saat + min(⌊u·360⌋, 359) × 10 sn`; **süre** `30 dk + u·90 dk` ve **bekleme** 10 sn'ye aşağı yuvarlanır.
- **Dosya sırası:** eski 20 şablon eski sırasıyla, sonra yeni 12'si tablodaki sırayla.

- [ ] Başarısız testler (tohum `plan6a-test-seed-0001`, başlangıç 1.798.761.600.000, `NewsModel(2)`, `from_ms` 0):
  - İlk dört haber: 13.310. sn `rumor_new_invention` SFBT +0,033803; 19.130. sn `rumor_confirmed_documents` SFBT +0,014487; 35.970. sn `rumor_factory_stop` LYLK −0,059954; 36.740. sn `rumor_denied_source` LYLK +0,059954 (±1e-6). Yalanlama ilk etkiyi tam geri alır.
  - 365 günde sayılar: `rumor` 1778, `rumor_confirmed` 1228, `rumor_denied` 550, `fundamental` 1434, `long_term` 279, `major` 51, `sector` 349; 5669 kimliğin hepsi farklı. Sahte hareket 1086, sızıntı 438 (15'i `major`).
  - İlk üç sızıntı: 37.590. sn `recall` RYHZ, 38 dakika, sızıntı −0,001741, haber anı −0,020101; 72.190. sn `new_product` EKTF, 107 dakika, +0,004273, +0,021482; 112.920. sn `contract_win` GVRC, 102 dakika, +0,002997, +0,014302 (±1e-6).
  - Çarpana bölünmüş sızıntı ve sahte hareket boylarının hepsi 0,00225-0,00825 aralığındadır, `major` dahil.
  - Tür kesme sırası testle sabittir: `n2-kind` 0,014 → `major`, 0,016 → `long_term`, 0,096 → `fundamental`, 0,51 → `rumor`.
  - **Donmuş girdi özeti:** `NewsModel(2)` alanları, şablonların (kimlik, tür, yön, sıra) listesi ve evrenin (kimlik, sınıf, sektör, bilanço günü) listesi tek bir SHA-256'ya sabittir; mesajı "yeni sürüm ve geçiş anı aç" der. `config.signal_accuracy`, yürürlükteki modelin `accuracy`'sine eşittir.
  - Her söylentinin tam bir takip haberi vardır; bekleme en az 10, en çok 1440 dakika, ortancası 100-145 dakika. Doğrulanma oranı 0,65-0,75.
  - Bütün anlar 10 sn'nin katıdır; `major` gücü sınıf 2'de 0,10-0,20 aralığındadır.
  - `from_ms`'e eşit ya da önceki olay yoktur; sızıntısı `from_ms`'ten önce başlayacak haber sızıntısız ve tam `A`'dır. `until_ms`'ten sonraki haber yoktur; ondan önceki söylentinin takip haberi vardır.
  - `news_public`: takipsiz satırda `follow_up_of` anahtarı yoktur; takipte ilk haberin `id`'sidir. Anahtar kümesi tam eşitlikle denetlenir: `effect`, güç, doğruluk ve sızıntı yoktur.
  - Şablon dosyası: 32 kimlik benzersiz; eski 20 şablonun metni aynıdır; `{company}` ya da `{sector}` dışında yer tutucu yoktur.
- [ ] Uygula. Commit: `feat(engine): news categories, rumour follow-ups and leaks`.

### Task 3: Simülatöre bağlama ve pencereden bağımsızlık

**Files:** Modify `simulator.py`; Test `test_simulator.py`, `test_properties.py`, `test_golden.py`.

**Interfaces — Produces:** `Simulator(..., schedule: tuple[tuple[NewsModel, int], ...] = ())`. Boş = yalnız eski model; mevcut testler değişmez.

- Saat başına olaylar bellekte tutulur. Süren etkiler, saatten 21 gün geri ve 3 saat ileri taranarak bulunur. Takip haberleri için 24 saat geri bakılır.
- Bilanço: `make_earnings` değişmez; geçişten sonra `apply_jump(0,25 × sürpriz × çarpan)` uygulanır.
- Olay yığınındaki (heap) kayda sıra numarası eklenir: aynı anda, aynı kimlikli iki takip haberi (çok seyrek) karşılaştırma hatası vermez. Yayımda aynı `id` bir kez kalır.

- [ ] Başarısız testler:
  - Geçiş 2. pencerenin sonunda, 8 pencere, 10 sn: tek `advance` ile her pencerede yeni `Simulator` kuran 8 `advance` **tam eşit** durum, fiyat ve haber verir. Aynısı 21 günü aşan bir dakikalık koşuda ve **iki geçişli** çizelgede (`NewsModel(2)`, sonra farklı sabitli `NewsModel(3)`) de geçerlidir.
  - İki geçişli koşu ile tek geçişli koşu, ikinci geçişten 2 saat öncesine kadar aynıdır.
  - Süren etkileri önce dolu, sonra boş önbellekle hesaplamak aynı baytları verir.
  - Sınıf 3 şirkette `surprise` 0,10 olan bilanço fiyatı `e^0,03125` ile çarpar (gürültüsüz).
  - Yayının bittiği andan sonra gelecek takip haberi `news.json`'da yoktur.
  - Geçiş anına kadar (o tick dahil) bütün fiyatlar boş çizelgeli koşuyla aynı, sonraki tick farklıdır.
  - Geçişten sonraki ilk tick'te hiçbir hisse %0,5'ten çok oynamaz (deneme tohumunda en çok %0,07).
  - `major` haberin tick'indeki fiyat sıçramayı içerir, bir önceki tick içermez.
  - 1 saatlik ve 1 dakikalık adımın 90 günlük varyansları birbirine yakındır (oran 0,85-1,15; ilk taslağın sabitleriyle denemede 1,08; 16 tohum).
  - Bir şirketi evrenden çıkarmak diğerlerinin fiyatını değiştirmez.
- [ ] **Altın test:** mevcut üç sabit **aynen kalır** ve eski modeli korur. Yeni modelin ikinci bir seti eklenir (aynı tohum, model 2 geçmişin başından beri; `GOLDEN_PRINT=1` ile üretilir, commit mesajında nedeni yazılır).
- [ ] Süre: bir günlük 10 sn üretim eskinin en çok 1,5 katı (denemede 2,5 → 3,1 sn).
- [ ] Commit: `feat(engine): run the new news model from a switch time`.

### Task 4: Durum v3, komutlar ve koruma

**Files:** Modify `state.py`, `cli.py`, `drill.py`, `history.py` (gerekirse), `docs/runbook.md`; Test `test_state.py`, `test_cli.py`, `test_drill.py`.

**Interfaces — Produces:** `SavedState.news_models: tuple[tuple[int, int], ...] = ()`; `state_to_bytes(state, fingerprint, news_models)`; `news_v2.schedule_for(saved: SavedState) -> tuple[tuple[NewsModel, int], ...]` (kayıtlı satırlar, ardından `LIVE_SCHEDULE`'ın henüz geçilmemiş satırları).

- [ ] Başarısız testler:
  - Elle yazılmış v2 JSON'u okunur, liste boş; yeniden yazılınca `"version":3` ve `"news_models":[]`. v1 ve v4 reddedilir. `[[2,true]]`, `[[2,1.5]]`, azalan zamanlar ve `MODELS`'ta olmayan sürüm `StateError`.
  - `advance`, çizelge boşken: tick, mum ve haber dosyaları bugünküyle bayt bayt aynıdır.
  - Durum geçişi geçince satır yazılır; sonra koddaki an değişse de yazılı değer kullanılır.
  - Penceresi **tam geçiş anında biten** `advance`: kayıt boş kalır, sonraki `advance` çalışır. Aynı sınırda drill yeşildir.
  - Durum geçişi geçmiş ama kayıt boş → çıkış 3, hiçbir dosya değişmez; mesaj iki zamanı ve runbook başlığını yazar.
  - **Eski commit'le yeniden çalıştırma:** eski modelle geçişin ötesine üretilmiş durum ve yayın kurulur → çıkış 3; çizelgedeki an durumun ve yayının ilerisine alınınca `advance` çalışır, yayımlanmış tick'ler değişmez.
  - Pencere başına denk gelmeyen an → çıkış 2.
  - Yayın durumun önünde ve yayımlanmış fiyatlar farklı → çıkış 3, ilk yazmadan önce. Aynı JSON başka sıkıştırma düzeyiyle yazılmışsa çalışır.
  - Drill: v2 durumdan, geçişi aşan canlı siteye ve v3 son duruma karşı yeşil; yanlış geçiş anıyla çıkış 5.
  - `genesis` geçmişin başlangıç anını yazar; o andan önceki bir söylentinin takip haberi hiçbir dosyada yoktur; sonraki `advance` çizelgeye bakmaz.
  - Hiçbir çıktı ya da hata mesajında tohum, güç ya da "doğru/yanlış" bilgisi yoktur.
- [ ] Runbook: 7'ye geçiş notu; 12'ye "geçişten önceki yedek kullanılabilir"; yeni "Model geçişi ve geri dönüş" bölümü: dondurulan girdiler, "Re-run kullanma" kuralı, çıkış 3'ün iki yeni nedeni ve kurtarma adımları.
- [ ] Commit: `feat(engine): state v3 with the news model switch`.

### Task 5: İstatistik testleri

**Files:** Create `engine/tests/test_news_edge.py`. Dakikalık adım, 8 sabit tohum × 46 gün (tek süreçte yaklaşık 3 dakika).

- [ ] Testler, model davranışı (komisyonsuz; parantezdeki değerler deneme kopyasında üç ayrı 8'li tohum grubunun sonucudur):
  - `fundamental`: ilk tick'teki pay, 1 saat sonrakinin en az %80'i ve en çok %100'ü (%91-93).
  - Haberden 30 dakika sonra alıp 3 saat tutmak: ortalama ±%0,15 (−0,05 … +0,04).
  - Haberden 1 dakika sonra alıp 3 saat tutmak: 0 ile +%0,50 arası (0,21-0,24).
  - Söylentiyi ilk tick'te alıp 24 saat tutmak: ortalama ±%0,40 (−0,20 … −0,02).
  - İlk 2 dakikanın yönü ile sonraki 58 dakikanın yönü arasında korelasyon ±0,10 (0,01-0,02).
  - Haber başına ortalama sıçrama söylentide 0,028-0,038 (0,033), `major`'da 0,11-0,17 (0,133-0,147).
  - Yıllık oynaklık (sınıf 1/2/3), habersiz ve haberli bütün günler: 50-70, 75-100, 95-130 (56-59, 82-87, 102-113); 1 < 2 < 3.
  - **Habersiz düşen:** saatlik değişimlerden haberli saatler (haberin saati ve sonraki) çıkarılır, sınıf çarpanına bölünür. Son 3 günün toplamına karşı sonraki 2 günün eğimi ±0,03 (−0,006 … +0,005). Gürültü 0,02 olsaydı −0,062 olurdu.
- [ ] Testler, ilk on kural: sınıf ortalamasına göre işlem başına (rotasyonda seçilen hisselerin sonraki 3 günü) üstünlük, üst sınır. Dakikalık adımda "ilk tick" haberden sonraki ilk dakikadır.

| Kural (tablodaki no) | Üst sınır % | Üç grup % |
| --- | --- | --- |
| 1. İyi haber, 1 gün (sektörsüz) | 0,9 | 0,02 / 0,41 / 0,33 |
| 2. Haber + bilanço, 3 saat | 0,55 (alt sınır 0) | 0,21 / 0,33 / 0,32 |
| 3. Uzun vadeli haber, 7 gün (21 yerine: süre 46 gün) | 4,5 | −0,34 / −0,55 / 0,92 |
| 4. Süren uzun vadeli haber | 1,4 | −0,39 / 0,65 / 0,14 |
| 5. Sınıf 3'te habersiz düşen | 1,1 | −0,10 / 0,47 / 0,12 |
| 6. İyi haber 10 dakika sonra, 3 gün | 0,9 | −0,42 / −0,27 / 0,10 |
| 7. RSI en yüksek | 0,9 | 0,25 / −0,06 / −0,61 |
| 8. 7 günün yükseleni | 0,9 | 0,18 / −0,16 / −0,41 |
| 9. Büyük haber, 3 saat | 5,5 | −1,59 / 1,70 / 0,53 |
| 10. 30 günün yükseleni | 1,6 | 0,14 / −0,12 / 0,05 |

- **Bu on sınırın gücü azdır.** Sınırlar yaklaşık 4 standart hatadır; büyük bir hatayı yakalar, küçük bir açığı yakalamaz. Örnek: gürültü 0,02 iken aynı 8 tohumda habersiz-düşen kuralı da sınırın altında kaldı. O açığı yukarıdaki **eğim testi** yakalar. Gürültünün 0,01'e çıkmasını eğim de ayırmaz (−0,012); onu Görev 2'deki donmuş girdi özeti ve Görev 1'in sabit değerleri tutar.
- Portföy tablosu teste girmez. Sabitler değişirse tarama 60 tohumla elle yinelenir ve PR'a yazılır.
- [ ] RED kanıtı: testler sabitler bozularak denenir (`AFTER_MEAN` 1,0 ve yarı güç → ilk tick payı ve 1 dakika testi kırılır; söylenti sıçraması 1,0·A → söylenti testi kırılır; `noise_std` 0,02 → eğim testi kırılır).
- [ ] Belgeler: ADR-0012 (haber anında etki, geriye bakış, geçiş anı; reddedilen seçenek: kesin ikinci yarı, +%40/ay); `tasarim.md`'de "Temelli haber…", "söylenti … sonra fiyat geri döner" ve "sinyaller 10'da 7" cümleleri (yalnız kullanıcı onayından sonra); `plan.md` çıktı tablosu (`follow_up_of`, yeni türler) ve `signal_accuracy` açıklaması; FR-02, 09, 10; `CHANGELOG.md` (`engine-v0.4.0`), `CLAUDE.md`.
- [ ] Tam doğrulama: motor testleri + kapsama, ruff, `sync_config --check`. Kod incelemesi, PR 1.

### Task 6: Canlı geçiş (PR 2)

- [ ] PR 1 birleşir. En az iki `publish` ve bir drill (`commits_back=1`) yeşildir; durum v3 olmuştur, fiyatlar eski modeldedir.
- [ ] `LIVE_SCHEDULE = ((2, <an>),)`; an, birleşmeden en az 48 saat sonraki ilk 00:00 UTC'dir. 48 saat, yayımlanmış 12-18 saatlik geleceği ve kaçan birkaç çalışmayı karşılar. Test: sabit pencere başındadır. PR 2 yalnız bu satır ve CHANGELOG'dur.
- [ ] Geçişten önce yerelde canlı sitenin kopyası ve sahte tohumla deneme: `advance` ile geçişi aş, `verify`, `drill`.
- [ ] Birleşmeden geçişten sonraki güne kadar hiçbir `publish` "Re-run" ile başlatılmaz. Geçişi içeren ilk `publish`'ten sonra: `check` 0, drill (`commits_back=4`) yeşil, `news.json`'da yeni türler, uygulama 0.3.0 telefonda açılıyor ve grafik çiziliyor.
- [ ] 7 gün sonra: haber sayısı günde 10-22, durum v3'te `[[2, <an>]]` yazılı, olay (`incident`) yok. Eski modeli silme işi 60 gün sonrası için açılır.

## Riskler

| Risk | Önlem |
| --- | --- |
| Canlı piyasa yanlış geçer | Uykuda birleştirme, 48 saat pay, iki koruma (çıkış 3), geri alma tek satır |
| Geçişten sonra model beğenilmez | Eski modele dönüş yok; yeni geçiş anıyla ileri düzeltme. Bu yüzden oyuncular gelmeden yapılmalıdır |
| Bulunmamış kazanç yolu | Görev 5'in testleri; kapalı testte (Faz 7) en çok kazananların işlemleri incelenir |
| Sert günler yeni oyuncuyu korkutur | Yoğunlaşma uyarısı, fonlar ve dersler; büyük haber sıklığı Karar 1 |

## MASVS ve gizlilik kontrol listesi

- [ ] Yeni secret, izin, ağ isteği ya da workflow yetkisi yok.
- [ ] Yayımlanan haberin anahtar kümesi testle sabit (Görev 2).
- [ ] Geçiş anı gizli değildir (kodda açık durur); tohumla ilgili bilgi vermez.

## Kararlar

**Verildi (kullanıcı, 2026-12-23):** haberden sonraki etki belirsizdir; haber büyüyebilir de sönebilir de.

**Açık, birlikte onaylanacak:**

1. **Büyük haberler (%10-20) bütün piyasada haftada yaklaşık bir gelsin mi?** Öneri: evet. Gerekçe: akılda kalan anlardır ve zarar kesin sınırını öğretir. Bedeli: bir hissenin %10'dan çok oynadığı günler %1,5'ten %3,5'e çıkar (çoğu, bütün haberlerin anında işlemesinden gelir).
2. **Yalanlama ne zaman gelsin?** Öneri: söylentiden 10 dakika - 24 saat sonra (ortanca 2 saat); gelince etki anında silinir. Gerekçe: "dakikalar" etkinin silinmesi için geçerlidir; yalanlama hep birkaç dakikada gelseydi söylentiyi yalnız o an ekranda olan görürdü.
3. **Haber listesi ne kadar geriye gitsin?** Öneri: 7 gün; uzun vadeli haber 21 gün. Gerekçe: daha eskisi fiyatı etkilemiyor. Yalnız uygulama ayarıdır.

Bilgi (karar değil): haberden önceki hareket bilerek küçüktür. Görünür sızıntı, ekranı izleyene gerçek kazanç verirdi.
