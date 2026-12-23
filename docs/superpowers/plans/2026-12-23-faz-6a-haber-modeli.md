# Faz 6a: Haber modeli (motor) — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Durum: Taslak (2026-12-23), kullanıcı onayı bekliyor.** Onaydan önce ürün kodu yazılmaz. Faz 6 uygulama işinden **önce**, ayrı PR'larla birleşir.

**Goal:** Haberin etkisi haber anında fiyata yansısın. Hızlı okuyan küçük bir üstünlük elde etsin, yarım saat sonra gelen haberin kendisinden bir şey kazanamasın. Söylentiler kısa sürede doğrulansın ya da yalanlansın; yalnız uzun vadeli haberler haftalarca etkili olsun.

**Architecture:**
- Yeni model, eskisinin yanında ayrı dosyadadır (`news_v2.py`). Motor belirli bir andan (**geçiş anı**) sonra yenisini kullanır; o ana kadar üretilen fiyatlar bayt bayt aynı kalır.
- Bütün olaylar ve süren etkileri tohum ile zamanın saf fonksiyonudur. Motor geriye 21 gün, ileriye 2 saat bakarak onları yeniden hesaplar; durum dosyasına bekleyen etki yazılmaz.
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
- Model sabitleri geçiş anından sonra değiştirilmez: geriye bakış geçmişi yeni sabitle hesaplardı. Değişiklik yeni bir geçiş anı ister.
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
| Haberden önce fiyat kımıldasın | Doğru, ama her haberde olursa grafik kesin işaret olur | Haberlerin dörtte biri 30-120 dakika önceden hafifçe (etkinin %15'i) sızar. Aynı görünen sahte hareketler de vardır |
| Yalan haber dakikalar içinde sıfırlansın | Doğru | Yalanlama gelince söylentinin etkisi o tick'te geri alınır |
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
- Sızıntı (`fundamental`, `major`, `long_term`): %25 olasılık, 30-120 dakika önce başlar, `0,15·A` doğrusal; haber anı `0,85·A` olur.
- Sahte hareket: şirket başına günde 0,15; `fundamental` gücünün %15'i, 30-120 dakika doğrusal, yalnız gürültüye eklenir ve onunla birlikte söner. Haberi yoktur.
- Adım: `boşluk' = (logP − logV − söylenti)·a + gürültü + sahte`; `V' = V + sürüklenme + değer gürültüsü + artışlar`; `P' = V' + söylenti' + boşluk'`; `a = e^(−ln2/2 · gün)`.
- Taban oynaklık: değer gürültüsü yıllık 0,30·m (0,25'ti), fiyat gürültüsünün durağan sapması 0,02·m (0,04'tü).

Son satırın nedeni: etkiler anında gelince fiyat ile değer arasındaki fark yalnız gürültü olur ve hep kapanır. Eski gürültüyle "3 günde en çok düşeni al" kuralı ayda ortanca +%8,7 kazandırıyordu (bekleyen +%3,4). Yeni değerlerle +%2,3'tür, bekleyenin altında kalır.

**Sabitlerin yeri:** `news_v2.py` başındaki adlandırılmış sabitler ve `model.py` (`VALUE_VOL_V2`, `NOISE_STD_V2`). Şablonlar `news_templates_v2.json`'dadır. Uygulama kullanmadığı için `config/game.json`'a girmez.

## Ölçüm

60 deneme tohumu × 120 gün (30 gün ısınma), 10 saniyelik adım, komisyon dahil. Oyuncu kuralları en çok 4 pozisyon, her biri portföyün dörtte biri. "Haber" = olumlu `fundamental`, `major`, `long_term` ve sektör haberi; oyuncunun **bütün gün** ekran başında olduğu varsayılır. Aynı formüller motorun deneme kopyasında da çalıştırıldı (16 tohum × 90 gün); sıçramalar ve oynaklık bu ölçümle uyuştu.

**Alma gecikmesine göre 30 günlük ortanca getiri**

| Haberden sonra alma | Bugün, 1 gün tut | Bugün, 3 gün tut | Yeni, 30 dk tut | Yeni, 3 saat tut | Yeni, 1 gün tut | Yeni, 3 gün tut |
| --- | --- | --- | --- | --- | --- | --- |
| 10 saniye | +23,9 | +31,9 | +3,0 | +3,2 | +4,7 | +4,5 |
| 1 dakika | +23,8 | +31,8 | +2,1 | +2,5 | +3,9 | +4,3 |
| 10 dakika | +24,1 | +31,4 | −2,5 | −2,4 | −0,1 | +2,3 |
| 30 dakika | +24,0 | +32,1 | −4,4 | −4,3 | −1,5 | +1,6 |
| 1 saat | +24,4 | +31,5 | −4,2 | −3,7 | −1,7 | +1,3 |
| 3 saat | +23,6 | +30,4 | −4,5 | −3,7 | −0,7 | +1,9 |

Karşılaştırma: 5 hisse alıp bekleyen bugün +2,7, yeni modelde +2,8 (p10/p90: −9,9 / +18,1).

| Diğer kurallar (30 gün, ortanca) | Bugün | Yeni |
| --- | --- | --- |
| Günde 4 kez bakıp yeni iyi haberi alan, 3 gün tutan | +30,4 | +2,8 |
| Olumlu söylentiyi 1 dakikada alan, 1 gün / 3 gün tutan | +9,9 / +7,5 | −1,3 / +1,4 |
| İyi bilançoyu 1 dakikada alan, 3 gün tutan | +18,6 | +1,9 |
| Haber ve bilançonun hepsini 10 saniyede alan, 3 saat tutan | — | +4,4 |
| Uzun vadeli haberi 10 sn / 3 saat sonra alan, 21 gün tutan | — | +4,7 / +4,0 |
| Habersiz sert yükselişi (4 sapma) alan, 3 saat tutan | 0,0 | 0,0 |
| 3 günde en çok düşeni alan, 3 gün tutan | −8,7 | +2,3 |

**Haberin etkisi, yönüne göre ortalama (%)**

| Tür | İlk tick | 1 dk | 10 dk | 30 dk | 1 saat | 1 gün |
| --- | --- | --- | --- | --- | --- | --- |
| Bugün `fundamental` | 0,0 | 0,0 | 0,0 | 0,0 | 0,1 | 1,9 |
| `major` | 13,5 | 13,7 | 14,5 | 14,8 | 14,8 | 14,8 |
| `sector` | 1,89 | 1,91 | 2,02 | 2,07 | 2,07 | 2,09 |
| Bilanço | 2,81 | 2,85 | 3,03 | 3,09 | 3,10 | 3,04 |
| `rumor` | 3,31 | 3,31 | 3,31 | 3,31 | 3,31 | 3,31 |

`major` sıçraması p5/p50/p95: 7,6 / 13,0 / 20,6.

| Piyasa | Bugün | Yeni |
| --- | --- | --- |
| Yıllık oynaklık, günlük değişimden (sınıf 1/2/3) | 50 / 69 / 101 | 59 / 87 / 115 |
| Yıllık oynaklık, 30 günlük değişimden | 76 / 79 / 87 | 57 / 84 / 107 |
| Bir hissenin %5 / %10 / %20'den çok oynadığı gün | %16,5 / 1,5 / 0,0 | %19,9 / 3,8 / 0,3 |
| Sektör fonunun günlük sapması | %2,0 | %2,5 |
| İyi sektör haberinden sonraki NAV'dan alıp 3 gün tutma (brüt) | +2,5 | +0,3 |
| %5 zarar kesin kayması: ortalama / p90 / p99 / en çok | 0,02 / 0,05 / 0,10 / 0,16 | 0,64 / 1,9 / 7,2 / 15,8 |

Okuma:

- **Hedefler tutuyor.** 10 saniyede alanın üstünlüğü ayda en çok birkaç puan; 30 dakikadan sonra yok. Günde birkaç kez bakan, bekleyenden geri kalmıyor. Bütün gün çevrimiçi olmak ligde belirleyici olmuyor.
- **Risk sınıfları anlam kazanıyor.** Bugün üç sınıfın aylık oynaklığı neredeyse aynı.
- **Bedeli:** tek günde %10'dan çok oynayan hisse sayısı 2,5 katına çıkar (20 hissede yaklaşık 1,3 günde bir). Zarar kes haberde tetiğin belirgin altından satabilir. Bu gerçekçidir ve derste anlatılır.
- **Sınırlar:** en çok dört pozisyonlu basit kurallar denendi; daha akıllı bir kural biraz daha iyi sonuç verebilir. 5 sapmalık habersiz yükselişler gerçekten sızıntı çıkıyor ve işlem başına +%6,8 bırakıyor, ama piyasada ayda bir kezden azdır.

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

- **Durum v3** = v2 + `news_model_from_ms: int | null`. `null`: geçiş henüz olmadı. Durum geçiş anını geçince değer yazılır ve artık koddaki sabite bakılmaz. v2 okunur (`null` sayılır) ve sonraki `advance`'te v3 yazılır; v1 yine reddedilir.
- **Geçiş anı** `news_v2.LIVE_SWITCH_MS: int | None`. İlk PR'da `None` (model uykuda), ikinci PR'da bir pencere başı. Yeni `genesis` bütün geçmişi yeni modelle kurar (değer 0).
- **Kural:** zamanı ≤ geçiş anı olan olaylar ve adımlar eski modeldir. Sızıntı ve sahte hareket yalnız başlangıçları geçişten sonraysa vardır.
- **Süren eski etkiler** kesilmez. Durumdaki değer-fiyat farkı 2 günlük, söylenti artığı 1,5 günlük yarı ömürle söner; fiyatta sıçrama olmaz. Bu birkaç günde eski haberlerin kazancı da azalarak sürer. Geçişten önceki söylentilere takip haberi gelmez.
- **Drill** geçiş süresince yeşil kalır: kod iki modeli de içerir, eski durumdan yeniden üretim geçiş anında kendiliğinden yeni modele geçer.
- **Yayın durumun önündeyse** motor pencereleri yeniden üretir. Yeni koruma: yeniden üretilen tick dosyası yayımlanmışından farklıysa yazmadan çıkış 3.
- **Geri dönüş.** Geçişten önce: `LIVE_SWITCH_MS` ileri alınır ya da `None` yapılır; veri değişmemiştir. Geçişten sonra eski modele dönülmez, düzeltme yeni bir geçiş anıyla ileri doğru yapılır. Eski kod v3 durumunu reddeder; bu yüzden ilk PR geri alınmaz (`git revert` yayını durdurur).
- **Temizlik:** eski model ve şablonlar, geçişten en az 60 gün sonra ayrı bir işle silinir (drill en çok 200 commit, yaklaşık 50 gün geriye gider).

## Alan denetimi

| Konu | Bulgu | Çözüm |
| --- | --- | --- |
| Haberin tick'i | Haber, fiyatının değiştiği tick'ten önce görünürse eski fiyattan alınabilir | Haber anı 10 sn ızgarasındadır; o tick'in fiyatı sıçramayı içerir (Görev 3 testi) |
| Zarar kes (Faz 5) | Sıçramada satış tetiğin çok altında olabilir | Kod değişmez: `tetik altı ilk tick` kuralı zaten böyle. Metin ve ders Faz 6'da |
| Fon emri (Faz 5) | Sektör haberi NAV'a aynı gün girer | Sonraki NAV kuralı yeterli; fonda haber kazancı kalmaz |
| Bilanço sırası | Bilanço rakamı eski değerden hesaplanır, etki sonra uygulanır | Sıra korunur; takvim oyuncuya açıktır, yön değildir |
| Temettü | Hak düşüşü ile haber aynı adımda olabilir | Olaylar bugünkü gibi zaman, sonra kimlik sırasıyla uygulanır |
| Seviyeler (Faz 6) | Dağılım değişti | Yeniden ölçüldü; rakamlar aynı kalır (Faz 6 planı) |
| Lig (#21) | Sürekli çevrimiçi olmanın üstünlüğü küçük ama sıfır değil | #21'e ölçüm tablosu eklenir |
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
def params_v2(company: Company) -> ModelParams
def step_v2(state, params, dt_days, z_value, z_price,
            moved=0.0, price_only=0.0, impact=0.0) -> CompanyState
def apply_jump(state, params, log_change) -> CompanyState   # value and price, floor kept
```

- [ ] Başarısız testler:
  - `decay`, 60 dakika: 0, 1, 5, 10, 30, 60, 90. dakikada 0,0; 0,129481; 0,500122; 0,750183; 0,984615; 1,0; 1,0 (±1e-6).
  - `linear`, 21 gün: 0, 7, 21, 30. günde 0; 1/3; 1; 1.
  - Sınıf 2 şirket, değer 100, fiyat 101, söylenti 0: 1 gün → fiyat 100,722631; 2 gün → 100,531802; 2 gün ve `z_value` 1 → değer 102,279161, fiyat 102,789285; 2 gün ve `z_price` 1 → fiyat 102,288231; 2 gün ve `moved` 0,05 → değer 105,161678, fiyat 105,686178 (±1e-6).
  - Söylenti artığı 0,10, 1,5 gün → 0,05, fiyat 99,670815.
  - `apply_jump(−0,12)` → değer 88,692044, fiyat 89,578964. Çok büyük düşüş tabanda durur.
  - Bir adım ile aynı süreyi bölen iki gürültüsüz adım aynı sonucu verir (±1e-9).
- [ ] Uygula. `test_golden.py` değişmeden geçer. Commit: `feat(engine): effect profiles and price step for the new news model`.

### Task 2: Olay üretimi, takip haberleri, şablonlar

**Files:** Create `news_templates_v2.json`; Modify `news_v2.py`, `news.py` (`NewsEvent.follow_up_of: str | None = None`), `publish.py` (`news_public`), `pyproject.toml` (paket verisi yalnız adla listeleniyorsa); Test `test_news_v2.py`, `test_publish.py`.

**Interfaces — Produces:**
```python
@dataclass(frozen=True)
class Hour:
    news: tuple[NewsEvent, ...]               # first items and their follow-ups (any later time)
    effects: tuple[tuple[str, Effect], ...]   # (company id, effect)
def events_of_hour(u: Universe, rng: Rng, hour_ms: int, accuracy: float, from_ms: int) -> Hour
def earnings_effects(c: Company, rng: Rng, week_index: int) -> list[Effect]
```

- `NewsEvent.effect` = haber anındaki sıçrama. Şirket haberinde çarpan ve sızıntı düşülmüş hâlidir, sektörde çarpansızdır.
- RNG akışları (eskilerle çakışmaz): `n2|<şirket ya da sektör>` (0 olay, 1 şablon, 2 güç, 3 an), `n2-kind|c`, `n2-leak|c` (0 var mı, 1 süre), `n2-resolve|c` (0 doğru mu, 1 bekleme, 2 şablon), `n2-false|c` (0 var mı, 1 güç, 2 yön, 3 an, 4 süre). Dalgalanma `a|c`.

- [ ] Başarısız testler (tohum `plan6a-test-seed-0001`, başlangıç 1.798.761.600.000, doğruluk 0,7, `from_ms` 0):
  - İlk dört haber: 13.310. sn `rumor_new_invention` SFBT +0,033803; 19.130. sn `rumor_confirmed_documents` SFBT +0,014487; 35.970. sn `rumor_factory_stop` LYLK −0,059954; 36.740. sn `rumor_denied_source` LYLK +0,059954 (±1e-6). Yalanlama ilk etkiyi tam geri alır.
  - 365 günde sayılar: `rumor` 1778, `rumor_confirmed` 1228, `rumor_denied` 550, `fundamental` 1434, `long_term` 279, `major` 51, `sector` 349; 5669 kimliğin hepsi farklı. Sahte hareket 1086, sızıntı 438.
  - Her söylentinin tam bir takip haberi vardır; bekleme en az 10, en çok 1440 dakika, ortancası 100-145 dakika. Doğrulanma oranı 0,65-0,75.
  - Bütün anlar 10 sn'nin katıdır; `major` gücü sınıf 2'de 0,10-0,20 aralığındadır.
  - `from_ms`'e eşit ya da önceki olay yoktur; sızıntısı `from_ms`'ten önce başlayacak haber sızıntısız ve tam `A`'dır.
  - `news_public`: takipsiz satırda `follow_up_of` anahtarı yoktur; takipte ilk haberin `id`'sidir. Anahtar kümesi tam eşitlikle denetlenir: `effect`, güç, doğruluk ve sızıntı yoktur.
  - Şablon dosyası: 32 kimlik benzersiz; eski 20 şablonun metni aynıdır; `{company}` ya da `{sector}` dışında yer tutucu yoktur.
- [ ] Uygula. Commit: `feat(engine): news categories, rumour follow-ups and leaks`.

### Task 3: Simülatöre bağlama ve pencereden bağımsızlık

**Files:** Modify `simulator.py`; Test `test_simulator.py`, `test_properties.py`, `test_golden.py`.

**Interfaces — Produces:** `Simulator(..., news_v2_from_ms: int | None = None)`. `None` = yalnız eski model; mevcut testler değişmez.

- Saat başına olaylar bellekte tutulur. Süren etkiler, saatten 21 gün geri ve 3 saat ileri taranarak bulunur. Takip haberleri için 24 saat geri bakılır.
- Bilanço: `make_earnings` değişmez; geçişten sonra sonucu `apply_jump` ile uygulanır.

- [ ] Başarısız testler:
  - Geçiş 2. pencerenin sonunda, 8 pencere, 10 sn: tek `advance` ile her pencerede yeni `Simulator` kuran 8 `advance` **tam eşit** durum, fiyat ve haber verir. Aynısı 21 günü aşan bir dakikalık koşuda da geçerlidir.
  - Geçiş anına kadar (o tick dahil) bütün fiyatlar `news_v2_from_ms=None` koşusuyla aynı, sonraki tick farklıdır.
  - Geçişten sonraki ilk tick'te hiçbir hisse %0,5'ten çok oynamaz (deneme tohumunda en çok %0,06).
  - `major` haberin tick'indeki fiyat sıçramayı içerir, bir önceki tick içermez.
  - 1 saatlik ve 1 dakikalık adımın 90 günlük varyansları birbirine yakındır (oran 0,85-1,15; denemede 1,08; 16 tohum).
  - Bir şirketi evrenden çıkarmak diğerlerinin fiyatını değiştirmez.
- [ ] **Altın test:** mevcut üç sabit **aynen kalır** ve eski modeli korur. Yeni modelin ikinci bir seti eklenir (aynı tohum, `news_v2_from_ms=0`; `GOLDEN_PRINT=1` ile üretilir, commit mesajında nedeni yazılır).
- [ ] Süre: bir günlük 10 sn üretim eskinin en çok 1,5 katı (denemede 2,5 → 3,1 sn).
- [ ] Commit: `feat(engine): run the new news model from a switch time`.

### Task 4: Durum v3, komutlar ve koruma

**Files:** Modify `state.py`, `cli.py`, `drill.py`, `history.py` (gerekirse), `docs/runbook.md`; Test `test_state.py`, `test_cli.py`, `test_drill.py`.

**Interfaces — Produces:** `SavedState.news_model_from_ms: int | None = None`; `state_to_bytes(state, fingerprint, news_model_from_ms)`; `news_v2.LIVE_SWITCH_MS: int | None = None`; `news_v2.switch_for(saved: SavedState) -> int | None`.

- [ ] Başarısız testler:
  - Elle yazılmış v2 JSON'u okunur, değer `None`; yeniden yazılınca `"version":3` ve `"news_model_from_ms":null`. v1 ve v4 reddedilir. `true`, `1.5` ve `"0"` değerleri `StateError`.
  - `advance`: `LIVE_SWITCH_MS` `None` iken tick, mum ve haber dosyaları bugünküyle bayt bayt aynıdır.
  - Geçiş anı durumun ilerisinde: durum onu geçince değer yazılır; sonra sabit değişse de yazılı değer kullanılır.
  - Durum geçiş anını geçmiş ama değeri `null` → çıkış 3, hiçbir dosya değişmez. Mesaj yalnız iki zamanı yazar.
  - Pencere başına denk gelmeyen `LIVE_SWITCH_MS` → çıkış 2.
  - Yayın durumun önünde ve yayımlanmış bir tick dosyası farklı → çıkış 3, hiçbir dosya değişmez. Aynıysa çalışır.
  - Drill: v2 durumdan, geçişi aşan canlı siteye ve v3 son duruma karşı yeşil; yanlış geçiş anıyla çıkış 5.
  - `genesis` 0 yazar; sonraki `advance` sabite bakmaz.
  - Hiçbir çıktı ya da hata mesajında tohum, güç ya da "doğru/yanlış" bilgisi yoktur.
- [ ] Runbook: 7'ye geçiş notu; 12'ye "geçişten önceki yedek kullanılabilir"; yeni "Model geçişi ve geri dönüş" bölümü.
- [ ] Commit: `feat(engine): state v3 with the news model switch`.

### Task 5: İstatistik testleri

**Files:** Create `engine/tests/test_news_edge.py`. Dakikalık adım, 8 sabit tohum × 46 gün (tek süreçte yaklaşık 3 dakika).

- [ ] Testler (işlem başına, komisyonsuz ortalama; parantezdeki değerler deneme kopyasında üç ayrı 8'li tohum grubunun sonucudur):
  - `fundamental`: ilk tick'teki pay, 1 saat sonrakinin en az %80'i ve en çok %100'ü (%91-93).
  - Haberden 30 dakika sonra alıp 3 saat tutmak: ortalama ±%0,15 (−0,04 … +0,03).
  - Haberden 1 dakika sonra alıp 3 saat tutmak: 0 ile +%0,50 arası (0,20-0,23; gidiş dönüş komisyonu %0,20'dir).
  - Söylentiyi ilk tick'te alıp 24 saat (sonucu dahil) tutmak: ortalama ±%0,40 (−0,16 … −0,01).
  - İlk 2 dakikanın yönü ile sonraki 58 dakikanın yönü arasında korelasyon ±0,10 (0,01-0,03).
  - Haber başına ortalama sıçrama söylentide 0,028-0,038 (0,033), `major`'da 0,11-0,17 (0,130-0,143; örnek az, 39-63 haber).
  - Yıllık oynaklık (sınıf 1/2/3): 50-70, 75-100, 95-130 (57-60, 85-89, 106-118); 1 < 2 < 3.
- Portföy kuralları (yukarıdaki tablo) teste girmez: 8 tohumda ortanca çok oynar. Sabitler değişirse ölçüm 60 tohumla elle yinelenir ve PR'a yazılır.
- [ ] RED kanıtı: testler sabitler bozularak denenir (`AFTER_MEAN` 1,0 ve yarı güç → ilk tick payı ve 1 dakika testi kırılır; söylenti sıçraması 1,0·A → söylenti testi kırılır).
- [ ] Belgeler: ADR-0012 (haber anında etki, geriye bakış, geçiş anı; reddedilen seçenek: kesin ikinci yarı, +%40/ay); `tasarim.md`'de "Temelli haber…" ve "sinyaller 10'da 7" cümleleri (yalnız kullanıcı onayından sonra); `plan.md` çıktı tablosu (`follow_up_of`, yeni türler) ve `signal_accuracy` açıklaması; FR-02, 09, 10; `CHANGELOG.md` (`engine-v0.4.0`), `CLAUDE.md`.
- [ ] Tam doğrulama: motor testleri + kapsama, ruff, `sync_config --check`. Kod incelemesi, PR 1.

### Task 6: Canlı geçiş (PR 2)

- [ ] PR 1 birleşir. En az iki `publish` ve bir drill (`commits_back=1`) yeşildir; durum v3 olmuştur, fiyatlar eski modeldedir.
- [ ] `LIVE_SWITCH_MS` = birleşmeden en az 48 saat sonraki ilk 00:00 UTC. 48 saat, yayımlanmış 12-18 saatlik geleceği ve kaçan birkaç çalışmayı karşılar. Test: sabit pencere başındadır. PR 2 yalnız bu satır ve CHANGELOG'dur.
- [ ] Geçişten önce yerelde canlı sitenin kopyası ve sahte tohumla deneme: `advance` ile geçişi aş, `verify`, `drill`.
- [ ] Geçişi içeren ilk `publish`'ten sonra: `check` 0, drill (`commits_back=4`) yeşil, `news.json`'da yeni türler, uygulama 0.3.0 telefonda açılıyor ve grafik çiziliyor.
- [ ] 7 gün sonra: haber sayısı günde 10-22, durum v3'te geçiş anı yazılı, olay (`incident`) yok. Eski modeli silme işi 60 gün sonrası için açılır.

## Riskler

| Risk | Önlem |
| --- | --- |
| Canlı piyasa yanlış geçer | Uykuda birleştirme, 48 saat pay, iki koruma (çıkış 3), geri alma tek satır |
| Geçişten sonra model beğenilmez | Eski modele dönüş yok; yeni geçiş anıyla ileri düzeltme. Bu yüzden oyuncular gelmeden yapılmalıdır |
| Bulunmamış kazanç yolu | Görev 5'in testleri; kapalı testte (Faz 7) en çok kazananların işlemleri incelenir |
| Sert günler yeni oyuncuyu korkutur | Yoğunlaşma uyarısı, fonlar ve dersler; büyük haber sıklığı Karar 2 |

## MASVS ve gizlilik kontrol listesi

- [ ] Yeni secret, izin, ağ isteği ya da workflow yetkisi yok.
- [ ] Yayımlanan haberin anahtar kümesi testle sabit (Görev 2).
- [ ] Geçiş anı gizli değildir (kodda açık durur); tohumla ilgili bilgi vermez.

## Kullanıcı kararları

1. **Kalan etki belirsiz olsun mu?** Öneri: evet; etkinin çoğu anında gelir, sonrası iki yöne de gidebilir. Gerekçe: "yarısı şimdi, yarısı kesin sonra" kuralı 10 saniyede alana ayda yaklaşık +%40 kazandırıyor. Sonradan değiştirmek yeni bir geçiş ister.
2. **Büyük haberler (%10-20) haftada bir gelsin mi?** Öneri: evet, bütün piyasada haftada yaklaşık bir. Gerekçe: oyunun akılda kalan anlarıdır ve zarar kesin sınırını öğretir. Bedeli: %10'dan çok oynayan hisse günleri %1,5'ten %3,8'e çıkar (bunun bir kısmı bütün haberlerin anında işlemesinden gelir).
3. **Haber listesi ne kadar geriye gitsin?** Öneri: 7 gün; uzun vadeli haber 21 gün. Gerekçe: daha eskisi fiyatı etkilemiyor. Yalnız uygulama ayarıdır, değiştirmek kolaydır.
