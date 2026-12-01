# X Admin Menü 1.0.0

Kendi Roblox oyunun için mobil uyumlu admin menüsü. Kara delik arka plan, dönen kırmızı X balonu.

> Bu bir **executor / hile scripti değildir**. Yalnızca sahibi olduğun (veya düzenleme yetkin olan) oyunda, Roblox Studio ile kurulur. Menü sadece adminlere verilir ve her istek sunucuda kontrol edilir.

## Hızlı yol: Command Bar (tek dosya)

1. Studio'da oyununu aç (Play'e basmadan).
2. **View > Command Bar**'ı aç.
3. `XAdminKur.lua` dosyasının tamamını yapıştır, **Enter**'a bas.
4. **Game Settings > Security** altında API Services ve Mesh / Image APIs'i aç, sonra **Play**.

Tekrar çalıştırırsan eski sürümün üstüne yazar. Bu yol henüz gerçek Studio'da denenmedi; Command Bar büyük yapıştırmada sorun çıkarırsa aşağıdaki dosyadan kurulumu kullan.

## Kurulum (dosyadan)

1. `XAdminMenu.rbxmx` dosyasını indir.
2. Roblox Studio'da oyununu aç → Explorer'da **ServerScriptService**'e sağ tık → **Insert from File** → dosyayı seç.
3. **Game Settings > Security**: `Enable Studio Access to API Services` (ayar kaydı için) ve `Allow Mesh / Image APIs` (gömülü görseller için) seçeneklerini aç.
4. **Play** ile test et, sonra **Publish** et.

Yapı şöyle olmalı:

```
ServerScriptService
└─ XAdminServer (Script)            src/XAdminServer.server.lua
   └─ XAdminClient (LocalScript)    src/XAdminClient.client.lua
      └─ XAdminImages (ModuleScript) src/XAdminImages.lua
```

## Görseller

Roblox, `ImageLabel` içinde **GitHub bağlantısından resim gösteremez**. İki yol var:

- **Hazır (varsayılan):** Görseller kodun içine gömülü. Yayınlanan oyunda da görünmesi için Creator Dashboard > oyunun ayarlarında **Enable Mesh / Image APIs** açık olmalı.
- **En net kalite (önerilen):** `assets/x-logo.png` ve `assets/kara-delik.png` dosyalarını Studio'da **Asset Manager** ile yükle, **Image ID**'leri kopyala ve `XAdminClient` en üstüne yaz:

```lua
local LOGO_ASSET_ID = 1234567890
local BACKGROUND_ASSET_ID = 1234567891
```

İkisi de olmazsa menü basit bir çizim (X harfi ve halka) gösterir ve uyarır.

## Admin ekleme

Oyun sahibi (grup oyununda grup sahibi) otomatik admindir. Başkaları için `XAdminServer` en üstünde:

```lua
local ADMIN_USER_IDS = { 123456789 }
```

Studio testinde herkes admindir (`STUDIO_EVERYONE_ADMIN`).

## Kullanım

- `—` ya da logoya dokun: balona küçülür. Balona dokun: açılır. Başlıktan ve balondan sürüklenir.
- PC: `RightControl` menü, `End` panik, `F` uçma (Araçlar sekmesinden değiştirilir).
- Sohbet: `/x help`, `/x menu`, `/x fly`, `/x speed 50`, `/x tp ad`, `/x bring ad`, `/x panic`.

Sekmeler: Ana Sayfa, Sunucu, Oyuncular, Karakter, Görsel, Oynanış, Yardımcı, Araçlar, Ayarlar, Gizlilik, Hakkında.

## Roblox sınırları (bilerek böyle)

| Özellik | Gerçek davranış |
|---|---|
| Kopyala (Job ID / Server ID) | Oyun scripti panoya yazamaz; metin seçili gösterilir, elle kopyalanır. |
| Sunucu listesi / Server Hop | Yalnızca yayınlanmış oyunun, bu scripti çalıştıran herkese açık sunucuları (MemoryStore). |
| Rejoin / teleport | Studio'da çalışmaz. Özel sunucuya yeniden katılma desteklenmez. |
| Anti-AFK | Boşta atılma engellenemez; süre dolmadan yeniden bağlanır. |
| Auto Rejoin | Sunucu kapanırken aktarır; atılma ve internet kopmasında çalışmaz. |
| Ekran görüntüsünde gizle | Yalnızca Roblox'un kendi çekim özelliği; telefon tuşları algılanamaz. |
| Kullanıcı adı gizle | Menü, baş üstü adlar ve oyuncu listesi; sohbet adları görünür. |

## Test durumu

Scriptler sahte (taklit) bir Roblox ortamında otomatik denendi. **Gerçek Roblox Studio'da henüz denenmedi.** Studio'da Output penceresinde `[XAdmin]` ile başlayan ya da kırmızı bir hata görürsen bildir.
