# Mimari

Bu doküman "parçalar neler ve veri nerede duruyor" sorusuna cevap verir. Her kararın gerekçesi `docs/adr/` altındadır; veri tabloları `docs/veri-modeli.md`, tehditler `docs/guvenlik.md` içindedir.

## Bağlam
Oyuncu yalnızca uygulamayla konuşur. Fiyatı motor üretir, telefon üretmez.

```mermaid
flowchart LR
    O([Oyuncu]) --> U[Flutter uygulaması]
    M[Fiyat motoru + zamanlanmış Actions] -->|statik dosyalar| P[(GitHub Pages)]
    P -->|fiyat, haber, bilanço| U
    U -.->|Faz 7: hesap ve yedek| S[(Supabase)]
```

## Kaplar
```mermaid
flowchart LR
    subgraph Actions[GitHub Actions, 6 saatte bir]
        E[Python motoru] --> ST[(Şifreli durum, repoda)]
        ST --> E
    end
    E -->|6 saatlik pencereler + manifest| P[(GitHub Pages)]
    subgraph Tel[Telefon]
        I[İndirme ve saat kırpma] --> D[(Yerel SQLite, drift)]
        D --> UI[Ekranlar]
    end
    P --> I
    D -.->|Faz 7: yedek, RLS ile| S[(Supabase: Auth + Postgres)]
```
Akış: motor durumu okur, ilerler, pencereleri yazar (ADR-0001, 0003, 0004); Pages dosyaları sunar (0002); uygulama indirir, saate göre kırpar (0006), işlemleri atomik olarak yerel veritabanına yazar (0007); hesap bağlanınca yedek Supabase'e gider (0008).

## Veri nerede, kime güvenilir

| Veri | Yer | Kim yazar | Kim okuyabilir | Güven |
| --- | --- | --- | --- | --- |
| Fiyat, haber, bilanço (pencere dosyaları) | Pages (herkese açık) | Motor | Herkes | Okuyan her şeyi görür; gizli iç değer yok, uygulama manifestin `schema_version` alanını ve JSON biçimini doğrular; manifest Ed25519 ile imzalı (ham bayt üzerinde `manifest.sig`) ve dosyalar SHA-256 ile bağlı; `fetch`/`verify`/`check` doğrular, uygulama tarafı doğrulama Faz 4'te ([#48](https://github.com/erenbag/stock-market-game/issues/48)) |
| Motor durumu (iç değerler, sayaçlar) | Repo, AES-GCM şifreli | Yalnızca Actions | Anahtarı olan | Anahtar `STATE_KEY` yalnızca Secrets'ta |
| Tohum, `STATE_KEY` | GitHub Secrets | Geliştirici | Yalnızca iş akışı | Repoya ve günlüğe girmez |
| Portföy, bakiye, emirler | Telefon SQLite | Uygulama | Cihaz sahibi | Cihaz kullanıcıya aittir; hile tek oyunculu oyunda kabul (liglerden önce) |
| Hesap, ilerleme yedeği | Supabase (Faz 7) | Giriş yapmış kullanıcı | Yalnızca kendi satırı (RLS) | Sunucu tarafında yetkilendirme; `service_role` anahtarı istemciye girmez |

**Güven sınırları:** (1) Pages/internet: içerik herkese açık kabul edilir, gizli bir şey konmaz. (2) Telefon: kullanıcı tarafından değiştirilebilir; oyunun adaleti buna dayanmaz, sıralama gelince bu sınır yeniden ele alınır. (3) Supabase: istemci doğrudan yazar, bu yüzden her tabloda RLS ve test zorunludur. (4) Actions: anahtar yalnızca burada bulunur.
