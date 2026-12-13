from flask import Flask, render_template, request, redirect
import os
import psycopg2

app = Flask(__name__)


def veritabanina_baglan():
    return psycopg2.connect(
        host="localhost",
        database=os.getenv("DB_NAME", "site_yonetim"),
        user=os.getenv("DB_USER", "postgres"),
        password=os.getenv("DB_PASSWORD", ""),
        port="5432"
    )


def sorgu(sql, parametreler=(), tek=False):
    baglanti = veritabanina_baglan()
    try:
        with baglanti.cursor() as imlec:
            imlec.execute(sql, parametreler)
            if imlec.description:
                sonuc = imlec.fetchone() if tek else imlec.fetchall()
            else:
                sonuc = None
        baglanti.commit()
        return sonuc
    except Exception:
        baglanti.rollback()
        raise
    finally:
        baglanti.close()


@app.route("/", methods=["GET", "POST"])
def ana_sayfa():
    if request.method == "POST":
        try:
            sorgu(
                "INSERT INTO daire (blok_id, daire_no, kat) VALUES (%s, %s, %s);",
                (request.form["blok_id"], request.form["daire_no"], request.form["kat"])
            )
            return redirect("/")
        except psycopg2.Error:
            return redirect("/?hata=kayit_hatasi")

    arama = request.args.get("arama", "")
    hata = request.args.get("hata", "")

    daireler = sorgu("""
        SELECT site.site_adi, blok.blok_adi, daire.daire_no,
               daire.kat, daire.daire_id, daire.blok_id,
               COALESCE((
                   SELECT STRING_AGG(kisi.kisi_adi || ' ' || kisi.soyadi || ' (' || COALESCE(NULLIF(kisi.telefon, ''), 'Belirtilmedi') || ')', ', ')
                   FROM daire_sakin
                   JOIN kisi ON kisi.kisi_id = daire_sakin.sakin_id
                   WHERE daire_sakin.daire_id = daire.daire_id
                     AND daire_sakin.bitis_tarihi IS NULL
               ), '') AS sakinler
        FROM daire
        JOIN blok ON blok.blok_id = daire.blok_id
        JOIN site ON site.site_id = blok.site_id
        WHERE CAST(daire.daire_no AS TEXT) LIKE %s
        ORDER BY site.site_adi, blok.blok_adi, daire.daire_no;
    """, ("%" + arama + "%",))

    bloklar = sorgu("""
        SELECT blok.blok_id, blok.blok_adi, site.site_adi
        FROM blok
        JOIN site ON site.site_id = blok.site_id
        ORDER BY site.site_adi, blok.blok_adi;
    """)

    siteler = sorgu("SELECT site_id, site_adi, adres FROM site ORDER BY site_adi;")
    calisanlar = sorgu("""
        SELECT calisan.kisi_id, kisi.kisi_adi, kisi.soyadi, calisan.gorev
        FROM calisan
        JOIN kisi ON kisi.kisi_id = calisan.kisi_id
        ORDER BY kisi.kisi_adi, kisi.soyadi;
    """)

    duyurular = sorgu("""
        SELECT duyuru.baslik, duyuru.icerik, duyuru.yayin_tarihi,
               site.site_adi, kisi.kisi_adi, kisi.soyadi
        FROM duyuru
        JOIN site ON site.site_id = duyuru.site_id
        JOIN calisan ON calisan.kisi_id = duyuru.yayinlayan_calisan_id
        JOIN kisi ON kisi.kisi_id = calisan.kisi_id
        ORDER BY duyuru.yayin_tarihi DESC, duyuru.duyuru_id DESC;
    """)
    konaklamalar = sorgu("""
        SELECT kisi.kisi_id, kisi.kisi_adi, kisi.soyadi, kisi.telefon,
               site.site_adi, blok.blok_adi, daire.daire_no,
               daire_sakin.baslangic_tarihi, daire_sakin.bitis_tarihi,
               daire.daire_id
        FROM daire_sakin
        JOIN kisi ON kisi.kisi_id = daire_sakin.sakin_id
        JOIN daire ON daire.daire_id = daire_sakin.daire_id
        JOIN blok ON blok.blok_id = daire.blok_id
        JOIN site ON site.site_id = blok.site_id
        ORDER BY site.site_adi, blok.blok_adi, daire.daire_no,
                 daire_sakin.baslangic_tarihi DESC;
    """)
    return render_template(
        "index.html",
        daireler=daireler,
        bloklar=bloklar,
        siteler=siteler,
        calisanlar=calisanlar,
        duyurular=duyurular,
        konaklamalar=konaklamalar,
        arama=arama,
        hata=hata
    )


@app.route("/sakin_ekle", methods=["POST"])
def sakin_ekle():
    try:
        sorgu(
            "SELECT fn_sakin_daire_tarih_ekle(%s, %s, %s, %s, %s, %s);",
            (
                request.form["daire_id"],
                request.form["kisi_adi"].strip(),
                request.form["soyadi"].strip(),
                request.form.get("telefon", "").strip(),
                request.form["baslangic_tarihi"],
                request.form.get("bitis_tarihi") or None
            )
        )
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=sakin_hatasi")


@app.route("/sakin_cikis", methods=["POST"])
def sakin_cikis():
    try:
        sorgu("""
            UPDATE daire_sakin
            SET bitis_tarihi = %s
            WHERE sakin_id = %s
              AND daire_id = %s
              AND bitis_tarihi IS NULL;
        """, (
            request.form["bitis_tarihi"],
            request.form["sakin_id"],
            request.form["daire_id"]
        ))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=sakin_hatasi")

@app.route("/daire_guncelle", methods=["POST"])
def daire_guncelle():
    try:
        sorgu("""
            UPDATE daire
            SET blok_id = %s, daire_no = %s, kat = %s
            WHERE daire_id = %s;
        """, (
            request.form["blok_id"],
            request.form["daire_no"],
            request.form["kat"],
            request.form["daire_id"]
        ))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=kayit_hatasi")


@app.route("/daire_sil/<int:daire_id>", methods=["POST"])
def daire_sil(daire_id):
    try:
        sorgu("DELETE FROM daire WHERE daire_id = %s;", (daire_id,))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=daire_bagli")


@app.route("/site_ekle", methods=["POST"])
def site_ekle():
    try:
        sorgu(
            "INSERT INTO site (site_adi, adres) VALUES (%s, %s);",
            (request.form["site_adi"].strip(), request.form["adres"].strip())
        )
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=kayit_hatasi")


@app.route("/blok_ekle", methods=["POST"])
def blok_ekle():
    try:
        sorgu(
            "INSERT INTO blok (site_id, blok_adi) VALUES (%s, %s);",
            (request.form["site_id"], request.form["blok_adi"].strip())
        )
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=kayit_hatasi")


@app.route("/blok_sil/<int:blok_id>", methods=["POST"])
def blok_sil(blok_id):
    try:
        sorgu("DELETE FROM blok WHERE blok_id = %s;", (blok_id,))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=blok_bagli")


@app.route("/site_sil/<int:site_id>", methods=["POST"])
def site_sil(site_id):
    try:
        sorgu("DELETE FROM site WHERE site_id = %s;", (site_id,))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=site_bagli")


@app.route("/kayitlar")
def kayitlar():
    daireler = sorgu("""
        SELECT daire.daire_id, blok.blok_adi, site.site_adi, daire.daire_no
        FROM daire
        JOIN blok ON blok.blok_id = daire.blok_id
        JOIN site ON site.site_id = blok.site_id
        ORDER BY site.site_adi, blok.blok_adi, daire.daire_no;
    """)
    kategoriler = sorgu(
        "SELECT kategori_id, kategori_adi FROM ariza_kategorisi ORDER BY kategori_adi;"
    )

    return render_template(
        "kayitlar.html",
        daireler=daireler,
        kategoriler=kategoriler,
        hata=request.args.get("hata", "")
    )


@app.route("/aidat_ekle", methods=["POST"])
def aidat_ekle():
    try:
        sorgu("""
            SELECT fn_aidat_ekle(%s, %s, %s, %s, %s);
        """, (
            request.form["daire_id"],
            request.form["ay"],
            request.form["yil"],
            request.form["tutar"],
            request.form["son_odeme_tarihi"]
        ))
        return redirect("/ozet")
    except psycopg2.Error:
        return redirect("/kayitlar?hata=aidat_hatasi")


@app.route("/ariza_ekle", methods=["POST"])
def ariza_ekle():
    try:
        sorgu("""
            SELECT fn_ariza_ekle(%s, %s, %s);
        """, (
            request.form["daire_id"],
            request.form["kategori_id"],
            request.form["aciklama"].strip()
        ))
        return redirect("/ozet")
    except psycopg2.Error:
        return redirect("/kayitlar?hata=daire_sakinsiz")


@app.route("/ariza_sil/<int:talep_id>", methods=["POST"])
def ariza_sil(talep_id):
    try:
        sorgu("DELETE FROM ariza_talebi WHERE talep_id = %s;", (talep_id,))
        return redirect("/ozet")
    except psycopg2.Error:
        return redirect("/ozet?hata=ariza_bagli")


@app.route("/odeme_ekle/<int:borc_id>", methods=["POST"])
def odeme_ekle(borc_id):
    try:
        sorgu(
            "SELECT fn_odeme_ekle(%s, %s, %s);",
            (borc_id, request.form["tutar"], request.form["yontem"])
        )
        return redirect("/ozet")
    except psycopg2.Error:
        return redirect("/ozet?hata=odeme_gecersiz")


@app.route("/ariza_durum_guncelle/<int:talep_id>", methods=["POST"])
def ariza_durum_guncelle(talep_id):
    durum = request.form["durum"]
    calisan_id = request.form.get("calisan_id") or None

    try:
        if durum == "Tamamlandi":
            aciklama = request.form.get("onarim_aciklama", "").strip()
            if not aciklama:
                aciklama = "Ariza tamamlandi."

            sorgu(
                "SELECT fn_onarim_ekle(%s, %s, %s);",
                (talep_id, calisan_id, aciklama)
            )
        else:
            sorgu("""
                UPDATE ariza_talebi
                SET durum = %s, atanan_calisan_id = %s
                WHERE talep_id = %s;
            """, (durum, calisan_id, talep_id))

        return redirect("/ozet")
    except psycopg2.Error:
        return redirect("/ozet?hata=durum_hatasi")


@app.route("/calisan_ekle", methods=["POST"])
def calisan_ekle():
    try:
        sorgu(
            "SELECT fn_calisan_ekle(%s, %s, %s, %s);",
            (
                request.form["kisi_adi"].strip(),
                request.form["soyadi"].strip(),
                request.form.get("telefon", "").strip(),
                request.form["gorev"].strip()
            )
        )
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=kayit_hatasi")


@app.route("/duyuru_ekle", methods=["POST"])
def duyuru_ekle():
    try:
        sorgu("""
            INSERT INTO duyuru
                (site_id, yayinlayan_calisan_id, baslik, icerik, yayin_tarihi)
            VALUES (%s, %s, %s, %s, CURRENT_DATE);
        """, (
            request.form["site_id"],
            request.form["calisan_id"],
            request.form["baslik"].strip(),
            request.form["icerik"].strip()
        ))
        return redirect("/")
    except psycopg2.Error:
        return redirect("/?hata=duyuru_hatasi")

@app.route("/ozet")
def ozet():
    aidatlar = sorgu("""
        SELECT borc.borc_id, blok.blok_adi, daire.daire_no,
               daire_borc_toplami(borc.daire_id),
               borc_odeme_toplami(borc.borc_id),
               borc_kalan_tutar(borc.borc_id),
               borc.son_odeme_tarihi, site.site_adi
        FROM daire_aidat AS borc
        JOIN daire ON daire.daire_id = borc.daire_id
        JOIN blok ON blok.blok_id = daire.blok_id
        JOIN site ON site.site_id = blok.site_id
        ORDER BY site.site_adi, blok.blok_adi, daire.daire_no;
    """)

    arizalar = sorgu("""
        SELECT ariza.talep_id, blok.blok_adi, site.site_adi,
               daire.daire_no, kisi.kisi_adi, kisi.soyadi,
               kategori.kategori_adi, ariza.aciklama, ariza.durum,
               ariza.acilis_tarihi, acik_ariza_sayisi(ariza.daire_id),
               ariza.atanan_calisan_id, kisi.telefon
        FROM ariza_talebi AS ariza
        JOIN daire ON daire.daire_id = ariza.daire_id
        JOIN blok ON blok.blok_id = daire.blok_id
        JOIN site ON site.site_id = blok.site_id
        JOIN kisi ON kisi.kisi_id = ariza.sakin_id
        JOIN ariza_kategorisi AS kategori
             ON kategori.kategori_id = ariza.kategori_id
        ORDER BY ariza.acilis_tarihi DESC, ariza.talep_id DESC;
    """)

    calisanlar = sorgu("""
        SELECT calisan.kisi_id, kisi.kisi_adi, kisi.soyadi, calisan.gorev
        FROM calisan
        JOIN kisi ON kisi.kisi_id = calisan.kisi_id
        ORDER BY kisi.kisi_adi, kisi.soyadi;
    """)

    return render_template(
        "ozet.html",
        aidatlar=aidatlar,
        arizalar=arizalar,
        calisanlar=calisanlar,
        hata=request.args.get("hata", "")
    )


if __name__ == "__main__":
    app.run()










