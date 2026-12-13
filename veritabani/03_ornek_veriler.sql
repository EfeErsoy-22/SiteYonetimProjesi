-- Uygulama formlarında kullanılacak başlangıç kayıtları.
INSERT INTO aidat_turu (tur_adi, aciklama)
VALUES ('Aylik aidat', 'Aylık site aidatı')
ON CONFLICT (tur_adi) DO NOTHING;

INSERT INTO ariza_kategorisi (kategori_adi)
VALUES ('Asansör'), ('Su'), ('Elektrik'), ('Diğer')
ON CONFLICT (kategori_adi) DO NOTHING;
