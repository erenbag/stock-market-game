# ADR-0013: Misafirin sunucuda kimliği yok, bulut kopyası bir SQLite dosyası

- **Durum:** Kabul edildi. ADR-0008'in anonim giriş ve `linkIdentityWithIdToken` ile bağlama kısmının yerine geçer; ADR-0008'in Supabase kararı kalır.
- **Tarih:** 2026-12-25

## Bağlam
ADR-0008 misafire ilk açılışta Supabase'te anonim bir kimlik verir ve sonra bu kimliği Google hesabına bağlar. `tasarim.md` ise yalnız "kayıt olmadan oynanır" der. Oyun misafirle eksiksiz çalışır, tek gerçek kaynak telefondaki defterdir (ADR-0007). Anonim kimlik oyuncuya bir şey kazandırmaz: telefon kaybolunca ona ulaşılamaz. Buna karşılık hiç hesap açmayacak oyuncu için de sunucuda kayıt oluşur, anonim kullanıcılar kendiliğinden silinmez ve kayıt açma IP başına saatte 30 ile sınırlıdır ([kaynak](https://supabase.com/docs/guides/auth/auth-anonymous)).

Kapalı test ve ilk mağaza sürümü hesapsız çıkar (kullanıcı kararı, 2026-12-25). Hesap iptal edilmedi; sonraki sürümün işidir ([Faz 7 planı](../superpowers/plans/2026-12-25-faz-7-hesap-yayin.md) > Bölüm C).

## Karar
- **Misafir sunucuda kayıtlı değildir.** Hesap açılmadan Supabase'e hiçbir istek gitmez. Misafir `install_id`'si yalnız defterde durur.
- **Hesap ilk girişte doğar.** Oyuncu isterse "Google ile giriş" yapar (`signInWithIdToken`); o an defterin kopyası yüklenir. Bağlanacak eski bir kimlik yoktur.
- **Kopya bir SQLite dosyasıdır.** `VACUUM INTO` ile alınan kopyadan `settings` satırları silinir, `install_id` sıfırlanır, dosya gzip'lenip tek satır olarak saklanır ([`veri-modeli.md`](../veri-modeli.md) §10). Sunucuda para hesabı yapılmaz.

## Sonuçlar
- İlk sürüm hiç kişisel veri toplamaz; veri güvenliği formu ve gizlilik metni kısa kalır (NFR-07).
- Hesap açılana kadar telefon değişince ya da uygulama silinince ilerleme kaybolur. Oyuncuya bir kez açıkça söylenir, Profil'de kalıcı yazar (FR-13).
- Tablo tablo JSON yazılmaz: geri yüklemede tetikleyicilerin istediği sırayı taklit etmek gerekmez, eski şema mevcut göçle açılır.
- İndirilen dosya güvenilmez girdidir: beklenen şema, `quick_check` ve A-1…A-14 denetlenmeden defterin yerine geçmez.
- Hesaba girerken hesapta başka bir kopya olabilir; iki kopya arasındaki seçim ayrı bir kuraldır (`veri-modeli.md` §10).
- Sunucu defterin içini sorgulayamaz. Lig gelince sunucuya ayrı veri gerekir; o iş ayrı ADR'dir.

## Değerlendirilen alternatifler
- Anonim giriş ve sonra bağlama (ADR-0008): yukarıdaki kayıt yükü; ayrıca Google hesabı daha önce kullanıldıysa bağlama yapılamaz ve iki kopya sorunu yine çözülmelidir.
- Baştan zorunlu hesap: `tasarim.md` ile çelişir, kişisel veriyi ve hukuki işi ilk sürüme taşır.
- Android bulut yedeği: WAL kipindeki defterin kopyası yarım olabilir ([`guvenlik.md`](../guvenlik.md) > Yedekleme).
- Tablo tablo JSON: tetikleyici sırası, ayrı bir biçim ve her şema sürümü için ayrı okuma kodu gerekir.
