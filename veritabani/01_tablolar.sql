-- Site yönetimi projesi
-- PostgreSQL tabloları (15 tablo)

CREATE TABLE site (
    site_id SERIAL PRIMARY KEY,
    site_adi VARCHAR(100) NOT NULL UNIQUE,
    adres TEXT NOT NULL
);

CREATE TABLE blok (
    blok_id SERIAL PRIMARY KEY,
    site_id INTEGER NOT NULL REFERENCES site(site_id),
    blok_adi VARCHAR(30) NOT NULL,
    UNIQUE (site_id, blok_adi)
);

CREATE TABLE daire (
    daire_id SERIAL PRIMARY KEY,
    blok_id INTEGER NOT NULL REFERENCES blok(blok_id),
    daire_no INTEGER NOT NULL CHECK (daire_no > 0),
    kat SMALLINT NOT NULL,
    UNIQUE (blok_id, daire_no)
);

-- Sakin ve çalışanlar ortak kisi tablosunun alt türleridir.
CREATE TABLE kisi (
    kisi_id SERIAL PRIMARY KEY,
    kisi_adi VARCHAR(60) NOT NULL,
    soyadi VARCHAR(60) NOT NULL,
    telefon VARCHAR(25) NOT NULL DEFAULT 'Belirtilmedi',
    email VARCHAR(120) UNIQUE
);

CREATE TABLE sakin (
    kisi_id INTEGER PRIMARY KEY REFERENCES kisi(kisi_id),
    kayit_tarihi DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE calisan (
    kisi_id INTEGER PRIMARY KEY REFERENCES kisi(kisi_id),
    gorev VARCHAR(60) NOT NULL,
    ise_baslama_tarihi DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE daire_sakin (
    sakin_id INTEGER NOT NULL REFERENCES sakin(kisi_id),
    daire_id INTEGER NOT NULL REFERENCES daire(daire_id),
    baslangic_tarihi DATE NOT NULL DEFAULT CURRENT_DATE,
    bitis_tarihi DATE,
    PRIMARY KEY (sakin_id, daire_id, baslangic_tarihi),
    CHECK (bitis_tarihi IS NULL OR bitis_tarihi >= baslangic_tarihi)
);

CREATE TABLE aidat_donemi (
    donem_id SERIAL PRIMARY KEY,
    ay SMALLINT NOT NULL CHECK (ay BETWEEN 1 AND 12),
    yil SMALLINT NOT NULL CHECK (yil >= 2000),
    UNIQUE (ay, yil)
);

CREATE TABLE aidat_turu (
    aidat_turu_id SERIAL PRIMARY KEY,
    tur_adi VARCHAR(60) NOT NULL UNIQUE,
    aciklama TEXT
);

CREATE TABLE daire_aidat (
    borc_id SERIAL PRIMARY KEY,
    daire_id INTEGER NOT NULL REFERENCES daire(daire_id),
    donem_id INTEGER NOT NULL REFERENCES aidat_donemi(donem_id),
    aidat_turu_id INTEGER NOT NULL REFERENCES aidat_turu(aidat_turu_id),
    tutar NUMERIC(10, 2) NOT NULL CHECK (tutar > 0),
    son_odeme_tarihi DATE NOT NULL,
    UNIQUE (daire_id, donem_id, aidat_turu_id)
);

CREATE TABLE odeme (
    odeme_id SERIAL PRIMARY KEY,
    borc_id INTEGER NOT NULL REFERENCES daire_aidat(borc_id),
    tutar NUMERIC(10, 2) NOT NULL CHECK (tutar > 0),
    odeme_tarihi DATE NOT NULL DEFAULT CURRENT_DATE,
    yontem VARCHAR(30) NOT NULL CHECK (yontem IN ('Banka', 'Nakit', 'Kredi karti'))
);

CREATE TABLE ariza_kategorisi (
    kategori_id SERIAL PRIMARY KEY,
    kategori_adi VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE ariza_talebi (
    talep_id SERIAL PRIMARY KEY,
    daire_id INTEGER NOT NULL REFERENCES daire(daire_id),
    sakin_id INTEGER NOT NULL REFERENCES sakin(kisi_id),
    kategori_id INTEGER NOT NULL REFERENCES ariza_kategorisi(kategori_id),
    atanan_calisan_id INTEGER REFERENCES calisan(kisi_id),
    aciklama TEXT NOT NULL,
    durum VARCHAR(20) NOT NULL DEFAULT 'Beklemede'
        CHECK (durum IN ('Beklemede', 'Islemde', 'Tamamlandi')),
    acilis_tarihi DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE onarim_kaydi (
    onarim_id SERIAL PRIMARY KEY,
    talep_id INTEGER NOT NULL REFERENCES ariza_talebi(talep_id),
    calisan_id INTEGER NOT NULL REFERENCES calisan(kisi_id),
    onarim_tarihi DATE NOT NULL DEFAULT CURRENT_DATE,
    aciklama TEXT NOT NULL
);

CREATE TABLE duyuru (
    duyuru_id SERIAL PRIMARY KEY,
    site_id INTEGER NOT NULL REFERENCES site(site_id),
    yayinlayan_calisan_id INTEGER NOT NULL REFERENCES calisan(kisi_id),
    baslik VARCHAR(150) NOT NULL,
    icerik TEXT NOT NULL,
    yayin_tarihi DATE NOT NULL DEFAULT CURRENT_DATE
);

