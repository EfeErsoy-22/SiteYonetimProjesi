# Site Yönetim Sistemi

Site, blok, daire, sakin, çalışan, aidat, ödeme, arıza ve duyuru işlemleri için hazırlanmış basit bir Flask ve PostgreSQL projesi.

## Klasörler

- `uygulama/`: Python uygulaması ve HTML sayfaları
- `veritabani/`: Tablolar, işlevler, tetikleyiciler ve başlangıç kayıtları

## Veritabanını hazırlama

Valentina Studio ile PostgreSQL sunucusunda `site_yonetim` adında boş bir veritabanı oluşturun. SQL dosyalarını bu sırayla çalıştırın:

1. `veritabani/01_tablolar.sql`
2. `veritabani/02_islevler_ve_tetikleyiciler.sql`
3. `veritabani/03_ornek_veriler.sql`

`01_tablolar.sql` dosyasını yalnızca boş veritabanında çalıştırın.

## Uygulamayı çalıştırma

PowerShell'de proje klasöründe:

```powershell
cd uygulama
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

PostgreSQL kullanıcı bilgilerini ortam değişkenleri olarak tanımlayın:

```powershell
$env:DB_NAME = "site_yonetim"
$env:DB_USER = "postgres"
$env:DB_PASSWORD = "PostgreSQL parolanız"
python app.py
```

Tarayıcıdan `http://127.0.0.1:5000` adresini açın. Veritabanı parolası GitHub deposuna eklenmemelidir.
