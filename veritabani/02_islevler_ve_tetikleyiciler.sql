-- İşlevler ve tetikleyiciler

CREATE OR REPLACE FUNCTION daire_borc_toplami(p_daire_id INTEGER)
RETURNS NUMERIC(10, 2) AS $$
    SELECT COALESCE(SUM(tutar), 0)::NUMERIC(10, 2)
    FROM daire_aidat
    WHERE daire_id = p_daire_id;
$$ LANGUAGE SQL;

CREATE OR REPLACE FUNCTION borc_odeme_toplami(p_borc_id INTEGER)
RETURNS NUMERIC(10, 2) AS $$
    SELECT COALESCE(SUM(tutar), 0)::NUMERIC(10, 2)
    FROM odeme
    WHERE borc_id = p_borc_id;
$$ LANGUAGE SQL;

CREATE OR REPLACE FUNCTION borc_kalan_tutar(p_borc_id INTEGER)
RETURNS NUMERIC(10, 2) AS $$
    SELECT COALESCE(
        (SELECT tutar FROM daire_aidat WHERE borc_id = p_borc_id)
        - (SELECT COALESCE(SUM(tutar), 0) FROM odeme WHERE borc_id = p_borc_id),
        0
    )::NUMERIC(10, 2);
$$ LANGUAGE SQL;

CREATE OR REPLACE FUNCTION acik_ariza_sayisi(p_daire_id INTEGER)
RETURNS INTEGER AS $$
    SELECT COUNT(*)::INTEGER
    FROM ariza_talebi
    WHERE daire_id = p_daire_id
      AND durum <> 'Tamamlandi';
$$ LANGUAGE SQL;

-- Bir daireye sakin ekler ve ilişki kaydını oluşturur.
CREATE OR REPLACE FUNCTION fn_sakin_ekle(
    p_daire_id INTEGER,
    p_ad VARCHAR,
    p_soyad VARCHAR,
    p_telefon VARCHAR
) RETURNS INTEGER AS $$
DECLARE
    v_kisi_id INTEGER;
BEGIN
    INSERT INTO kisi (kisi_adi, soyadi, telefon)
    VALUES (p_ad, p_soyad, COALESCE(NULLIF(p_telefon, ''), 'Belirtilmedi'))
    RETURNING kisi_id INTO v_kisi_id;

    INSERT INTO sakin (kisi_id) VALUES (v_kisi_id);

    INSERT INTO daire_sakin (sakin_id, daire_id)
    VALUES (v_kisi_id, p_daire_id);

    RETURN v_kisi_id;
END;
$$ LANGUAGE plpgsql;

-- Aidat dönemi yoksa oluşturur ve daire borcunu ekler.
CREATE OR REPLACE FUNCTION fn_aidat_ekle(
    p_daire_id INTEGER,
    p_ay INTEGER,
    p_yil INTEGER,
    p_tutar NUMERIC,
    p_son_odeme_tarihi DATE
) RETURNS INTEGER AS $$
DECLARE
    v_donem_id INTEGER;
    v_tur_id INTEGER;
    v_borc_id INTEGER;
BEGIN
    INSERT INTO aidat_donemi (ay, yil)
    VALUES (p_ay, p_yil)
    ON CONFLICT (ay, yil) DO NOTHING;

    SELECT donem_id INTO v_donem_id
    FROM aidat_donemi
    WHERE ay = p_ay AND yil = p_yil;

    SELECT aidat_turu_id INTO v_tur_id
    FROM aidat_turu
    WHERE tur_adi = 'Aylik aidat';

    IF v_tur_id IS NULL THEN
        RAISE EXCEPTION 'Aylik aidat türü bulunamadı.';
    END IF;

    INSERT INTO daire_aidat
        (daire_id, donem_id, aidat_turu_id, tutar, son_odeme_tarihi)
    VALUES
        (p_daire_id, v_donem_id, v_tur_id, p_tutar, p_son_odeme_tarihi)
    RETURNING borc_id INTO v_borc_id;

    RETURN v_borc_id;
END;
$$ LANGUAGE plpgsql;

-- Aktif sakini bulur ve arıza talebini kaydeder.
CREATE OR REPLACE FUNCTION fn_ariza_ekle(
    p_daire_id INTEGER,
    p_kategori_id INTEGER,
    p_aciklama TEXT
) RETURNS INTEGER AS $$
DECLARE
    v_sakin_id INTEGER;
    v_talep_id INTEGER;
BEGIN
    SELECT sakin_id INTO v_sakin_id
    FROM daire_sakin
    WHERE daire_id = p_daire_id AND bitis_tarihi IS NULL
    ORDER BY baslangic_tarihi DESC
    LIMIT 1;

    IF v_sakin_id IS NULL THEN
        RAISE EXCEPTION 'Bu dairede aktif sakin bulunamadı.';
    END IF;

    INSERT INTO ariza_talebi (daire_id, sakin_id, kategori_id, aciklama)
    VALUES (p_daire_id, v_sakin_id, p_kategori_id, p_aciklama)
    RETURNING talep_id INTO v_talep_id;

    RETURN v_talep_id;
END;
$$ LANGUAGE plpgsql;

-- Ödeme ekler. Tutar kontrolünü odeme tetikleyicisi yapar.
CREATE OR REPLACE FUNCTION fn_odeme_ekle(
    p_borc_id INTEGER,
    p_tutar NUMERIC,
    p_yontem VARCHAR
) RETURNS INTEGER AS $$
DECLARE
    v_odeme_id INTEGER;
BEGIN
    INSERT INTO odeme (borc_id, tutar, yontem)
    VALUES (p_borc_id, p_tutar, p_yontem)
    RETURNING odeme_id INTO v_odeme_id;

    RETURN v_odeme_id;
END;
$$ LANGUAGE plpgsql;

-- Onarım kaydı ekler; tetikleyici arıza durumunu tamamlandı yapar.
CREATE OR REPLACE FUNCTION fn_onarim_ekle(
    p_talep_id INTEGER,
    p_calisan_id INTEGER,
    p_aciklama TEXT
) RETURNS INTEGER AS $$
DECLARE
    v_onarim_id INTEGER;
BEGIN
    INSERT INTO onarim_kaydi (talep_id, calisan_id, aciklama)
    VALUES (p_talep_id, p_calisan_id, p_aciklama)
    RETURNING onarim_id INTO v_onarim_id;

    RETURN v_onarim_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION fn_calisan_ekle(
    p_ad VARCHAR,
    p_soyad VARCHAR,
    p_telefon VARCHAR,
    p_gorev VARCHAR
) RETURNS INTEGER AS $$
DECLARE
    v_kisi_id INTEGER;
BEGIN
    INSERT INTO kisi (kisi_adi, soyadi, telefon)
    VALUES (p_ad, p_soyad, COALESCE(NULLIF(p_telefon, ''), 'Belirtilmedi'))
    RETURNING kisi_id INTO v_kisi_id;

    INSERT INTO calisan (kisi_id, gorev)
    VALUES (v_kisi_id, p_gorev);

    RETURN v_kisi_id;
END;
$$ LANGUAGE plpgsql;

-- Tetikleyici 1: Bir sakin aynı anda yalnızca bir dairede oturabilir.
CREATE OR REPLACE FUNCTION trg_daire_sakin_kontrol()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.bitis_tarihi IS NULL AND EXISTS (
        SELECT 1 FROM daire_sakin
        WHERE sakin_id = NEW.sakin_id AND bitis_tarihi IS NULL
    ) THEN
        RAISE EXCEPTION 'Sakinin zaten aktif bir daire kaydı var.';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS daire_sakin_kontrol ON daire_sakin;
CREATE TRIGGER daire_sakin_kontrol
BEFORE INSERT ON daire_sakin
FOR EACH ROW EXECUTE FUNCTION trg_daire_sakin_kontrol();

-- Tetikleyici 2: Ödeme borç tutarını aşamaz.
CREATE OR REPLACE FUNCTION trg_odeme_kontrol()
RETURNS TRIGGER AS $$
DECLARE
    v_borc NUMERIC(10, 2);
    v_odenen NUMERIC(10, 2);
BEGIN
    SELECT tutar INTO v_borc
    FROM daire_aidat
    WHERE borc_id = NEW.borc_id
    FOR UPDATE;

    IF v_borc IS NULL THEN
        RAISE EXCEPTION 'Aidat borcu bulunamadı.';
    END IF;

    SELECT COALESCE(SUM(tutar), 0) INTO v_odenen
    FROM odeme
    WHERE borc_id = NEW.borc_id;

    IF NEW.tutar <= 0 OR NEW.tutar > v_borc - v_odenen THEN
        RAISE EXCEPTION 'Ödeme tutarı kalan borçtan fazla olamaz.';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS odeme_kontrol ON odeme;
CREATE TRIGGER odeme_kontrol
BEFORE INSERT ON odeme
FOR EACH ROW EXECUTE FUNCTION trg_odeme_kontrol();

-- Tetikleyici 3: Arıza talebini yalnızca dairede oturan sakin açabilir.
-- Ayrıca tamamlanan talepte çalışan bulunmalı ve onarılmış talep açılamaz.
CREATE OR REPLACE FUNCTION trg_ariza_kontrol()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NOT EXISTS (
        SELECT 1 FROM daire_sakin
        WHERE sakin_id = NEW.sakin_id
          AND daire_id = NEW.daire_id
          AND bitis_tarihi IS NULL
    ) THEN
        RAISE EXCEPTION 'Sakin bu dairede oturmuyor.';
    END IF;

    IF NEW.durum = 'Tamamlandi'
       AND NEW.atanan_calisan_id IS NULL THEN
        RAISE EXCEPTION 'Tamamlanan talep için çalışan seçilmelidir.';
    END IF;

    IF TG_OP = 'UPDATE' AND NEW.durum <> 'Tamamlandi'
       AND EXISTS (
           SELECT 1 FROM onarim_kaydi
           WHERE talep_id = OLD.talep_id
       ) THEN
        RAISE EXCEPTION 'Onarım kaydı olan talep tekrar açılamaz.';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS ariza_kontrol ON ariza_talebi;
CREATE TRIGGER ariza_kontrol
BEFORE INSERT OR UPDATE ON ariza_talebi
FOR EACH ROW EXECUTE FUNCTION trg_ariza_kontrol();

-- Tetikleyici 4: Onarım eklenince talep tamamlanır ve çalışan atanır.
CREATE OR REPLACE FUNCTION trg_onarim_tamamla()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE ariza_talebi
    SET durum = 'Tamamlandi',
        atanan_calisan_id = NEW.calisan_id
    WHERE talep_id = NEW.talep_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS onarim_tamamla ON onarim_kaydi;
CREATE TRIGGER onarim_tamamla
AFTER INSERT ON onarim_kaydi
FOR EACH ROW EXECUTE FUNCTION trg_onarim_tamamla();





-- Sakin ve daire arasındaki kalış tarihlerini kaydeder.
CREATE OR REPLACE FUNCTION fn_sakin_daire_tarih_ekle(
    p_daire_id INTEGER,
    p_ad VARCHAR,
    p_soyad VARCHAR,
    p_telefon VARCHAR,
    p_baslangic_tarihi DATE,
    p_bitis_tarihi DATE
) RETURNS INTEGER AS $$
DECLARE
    v_kisi_id INTEGER;
BEGIN
    IF p_baslangic_tarihi IS NULL THEN
        RAISE EXCEPTION 'Başlangıç tarihi girilmelidir.';
    END IF;

    IF p_bitis_tarihi IS NOT NULL AND p_bitis_tarihi < p_baslangic_tarihi THEN
        RAISE EXCEPTION 'Bitiş tarihi başlangıç tarihinden önce olamaz.';
    END IF;

    INSERT INTO kisi (kisi_adi, soyadi, telefon)
    VALUES (p_ad, p_soyad, COALESCE(NULLIF(p_telefon, ''), 'Belirtilmedi'))
    RETURNING kisi_id INTO v_kisi_id;

    INSERT INTO sakin (kisi_id) VALUES (v_kisi_id);

    INSERT INTO daire_sakin
        (sakin_id, daire_id, baslangic_tarihi, bitis_tarihi)
    VALUES
        (v_kisi_id, p_daire_id, p_baslangic_tarihi, p_bitis_tarihi);

    RETURN v_kisi_id;
END;
$$ LANGUAGE plpgsql;

