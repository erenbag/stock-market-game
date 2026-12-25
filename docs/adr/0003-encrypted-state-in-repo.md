# ADR-0003: Şifreli durum dosyası repoda

- **Durum:** Kabul edildi (Faz 3'te uygulanacak)
- **Tarih:** 2026-12-15

## Bağlam
Motor kesintisiz devam etmeli (FR-18): her çalışma bir öncekinin durumundan sürer. Actions çalışmaları arasında dosya sistemi korunmaz. Durum, gelecek fiyatları üretebilecek iç değerleri taşır; açık kalırsa piyasa önceden okunur.

## Karar
Durum dosyası AES-GCM ile şifrelenir (biçim `SMG1`, durum sürümü 3, tohum yerine parmak izi ve geçilen haber modellerini taşır; sürüm 2 de okunur, [ADR-0012](0012-news-effect-at-once.md)) ve repoya commit edilir. Anahtar `STATE_KEY` olarak GitHub Secrets'ta durur, repoya girmez. Kayıt `plan.md` Kararlar #2. `main` korumalı olduğundan (PR + zorunlu kontroller) yayın iş akışı durumu orada değil, korumasız ayrı `engine-state` dalına commit'ler; Pages içeriği ayrıca dağıtılır.

## Sonuçlar
- Ek depolama hizmeti yok; durum git geçmişiyle sürümlenir ve geri alınabilir.
- Dosya bozulur ya da oynanırsa GCM doğrulaması reddeder (çıkış kodu 3).
- Repo public olduğundan güvenlik anahtarın gizliliğine bağlıdır; anahtar sızarsa geçmişteki durumlar da açılır. Anahtar döndürme ve olay planı `docs/guvenlik.md`'de.
- Her çalışma `engine-state` dalında bir commit üretir (`main` geçmişi şişmez, korumalı kalır); geçmiş şişer. Gerekirse eski commit'ler budanır.
- Uygulama durumu (iş akışı, commit) Faz 3'te yazılır; motor tarafı Faz 2'de hazır.

## Değerlendirilen alternatifler
- Actions artifact/cache: süresi dolar, bütünlük ve geri alma zayıf.
- Dış depolama (S3, Supabase Storage): ek hesap ve gizli bilgi.
- Şifresiz durum: gelecek fiyatlar okunabilir.
