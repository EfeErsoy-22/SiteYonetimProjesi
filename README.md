# Site Yönetim Sistemi

Site, blok, daire, sakin, çalışan, aidat, ödeme, arıza ve duyuru işlemleri için hazırlanmış basit bir Flask ve PostgreSQL projesi.

## Klasörler

- `uygulama/`: Python uygulaması ve HTML sayfaları
- `veritabani/`: Tablolar, işlevler, tetikleyiciler ve başlangıç kayıtları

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

Tarayıcıdan `http://127.0.0.1:5000` adresini açın.
