# ADR-0008: Supabase (Firebase yerine)

- **Durum:** Kabul edildi. `tasarim.md`'deki "Giriş: Firebase (öneri)" ifadesinin yerine geçer. Anonim giriş ve `linkIdentityWithIdToken` ile bağlama kısmı 2026-12-25'te değişti: yerine [ADR-0013](0013-guest-without-server-identity.md) geçer; Supabase kararı geçerlidir.
- **Tarih:** 2026-12-16

## Bağlam
Faz 7'de hesap bağlama ve ilerleme yedeği gerekir (FR-13, FR-14). `tasarim.md` Firebase önerir; onaylı olduğundan değiştirilmedi, bu ADR onun yerine geçer. Uygulama çevrimdışı öncelikli (ADR-0007); bulut yalnızca yedek ve taşımadır. Lig sorguları 2. aşamada beklenir.

## Karar
Hesap ve bulut verisi için Supabase: Auth, Postgres ve satır düzeyi güvenlik (RLS). Misafir anonim girişle başlar; Google ile `linkIdentityWithIdToken` kullanılarak bağlanır (veri kaybı olmadan). Kaynak: https://supabase.com/docs/guides/auth/auth-identity-linking

## Sonuçlar
- Artılar: SQL/Postgres, gerçek işlemler, RLS, açık kaynak, lig ve sıralama sorgularına uygun; yerel SQLite ile aynı ilişkisel düşünce.
- Ücretsiz planda 1 hafta hareketsiz proje duraklatılır (https://supabase.com/docs/guides/platform/free-project-pausing, https://supabase.com/pricing). Önlem: yayın hattı düzenli hafif sorgu atar; yayından sonra ücretli plana geçilir.
- Firestore gibi hazır çevrimdışı eşitleme yok; çevrimdışı çalışmayı yerel SQLite sağlar, eşitleme yazılacak bir iştir.
- RLS kuralı yanlışsa veri sızar; Supabase CLI ile yerel RLS testleri zorunlu (`docs/test-stratejisi.md`).
- Ücretsiz planda en çok 2 aktif proje: biri geliştirme için ayrılır, üretim için tek proje kalır.

## Değerlendirilen alternatifler
- Firebase (Auth + Firestore): hazır çevrimdışı eşitleme var, ama NoSQL, işlem ve sorgu sınırlı; lig için zayıf.
- Kendi sunucumuz: ADR-0001 ile çelişir, bakım yükü.
