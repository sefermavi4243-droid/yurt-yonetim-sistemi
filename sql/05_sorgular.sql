USE YurtYonetimDB;
GO

/* ---------------------------------------------------------------------
   S1 - Yurtta kalan öğrencilerin oda ve okul bilgileri
   İhtiyaç : Öğrenci yerleştirme listesi (resepsiyon / idare)
   Yapılar : INNER JOIN (7 tablo), WHERE, ORDER BY
   --------------------------------------------------------------------- */
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, u.UniversiteAdi, o.Bolum,
        b.BlokAdi + N'-' + od.OdaNo + N'/' + y.YatakNo AS Konum, t.TipAdi AS OdaTipi,
        yr.BaslangicTarihi
FROM    Ogrenciler o
INNER JOIN Universiteler  u  ON u.UniversiteID = o.UniversiteID
INNER JOIN Yerlestirmeler yr ON yr.OgrenciID   = o.OgrenciID AND yr.BitisTarihi IS NULL
INNER JOIN Yataklar       y  ON y.YatakID      = yr.YatakID
INNER JOIN Odalar         od ON od.OdaID       = y.OdaID
INNER JOIN Bloklar        b  ON b.BlokID       = od.BlokID
INNER JOIN OdaTipleri     t  ON t.OdaTipID     = od.OdaTipID
WHERE   o.Durum = N'Aktif'
ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo;
GO

/* ---------------------------------------------------------------------
   S2 - Oda bazında kapasite ve doluluk durumu
   İhtiyaç : Oda ve yatak kapasitesinin yönetilmesi
   Yapılar : INNER + LEFT JOIN, GROUP BY, COUNT, SUM, CASE, ORDER BY
   --------------------------------------------------------------------- */
SELECT  b.BlokAdi, od.OdaNo, od.Kat, t.TipAdi, t.Kapasite, od.Durum AS OdaDurumu,
        COUNT(yr.YerlestirmeID)                         AS KalanOgrenci,
        SUM(CASE WHEN y.Durum = N'Boş' THEN 1 ELSE 0 END)      AS BosYer,   -- arızalı yataklar boş sayılmaz
        SUM(CASE WHEN y.Durum = N'Arızalı' THEN 1 ELSE 0 END) AS ArizaliYatak
FROM    Odalar od
INNER JOIN Bloklar    b ON b.BlokID   = od.BlokID
INNER JOIN OdaTipleri t ON t.OdaTipID = od.OdaTipID
INNER JOIN Yataklar   y ON y.OdaID    = od.OdaID
LEFT  JOIN Yerlestirmeler yr ON yr.YatakID = y.YatakID AND yr.BitisTarihi IS NULL
GROUP BY b.BlokAdi, od.OdaNo, od.Kat, t.TipAdi, t.Kapasite, od.Durum
ORDER BY b.BlokAdi, od.OdaNo;
GO

/* ---------------------------------------------------------------------
   S3 - Doluluk oranı %50'nin üzerindeki bloklar
   İhtiyaç : Kapasite planlaması (hangi bloklar dolmak üzere)
   Yapılar : LEFT JOIN, GROUP BY, HAVING, COUNT, SUM, hesaplanan alan
   --------------------------------------------------------------------- */
SELECT  b.BlokAdi,
        CASE b.Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END AS Cinsiyet,
        COUNT(y.YatakID)                                        AS ToplamYatak,
        SUM(CASE WHEN y.Durum = N'Dolu' THEN 1 ELSE 0 END)      AS DoluYatak,
        CAST(100.0 * SUM(CASE WHEN y.Durum = N'Dolu' THEN 1 ELSE 0 END) / NULLIF(COUNT(y.YatakID), 0) AS DECIMAL(5,1)) AS DolulukYuzde
FROM    Bloklar b
LEFT JOIN Odalar   od ON od.BlokID = b.BlokID
LEFT JOIN Yataklar y  ON y.OdaID   = od.OdaID
GROUP BY b.BlokAdi, b.Cinsiyet
HAVING  100.0 * SUM(CASE WHEN y.Durum = N'Dolu' THEN 1 ELSE 0 END) / NULLIF(COUNT(y.YatakID), 0) > 50  -- odası olmayan blokta 0'a bölme olmaz
ORDER BY DolulukYuzde DESC;
GO

/* ---------------------------------------------------------------------
   S4 - Borçlu öğrenciler ve toplam borçları
   İhtiyaç : Yurt ücretlerinin ve ödemelerin takibi
   Yapılar : Alt sorgu (FROM içinde türetilmiş tablo), INNER/LEFT JOIN,
             GROUP BY, HAVING, SUM, COUNT, ORDER BY
   --------------------------------------------------------------------- */
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, o.VeliTelefon,
        COUNT(t.TahakkukID)                         AS TahakkukSayisi,
        SUM(t.Tutar)                                AS ToplamTahakkuk,
        SUM(ISNULL(p.Odenen, 0))                    AS ToplamOdenen,
        SUM(t.Tutar - ISNULL(p.Odenen, 0))          AS KalanBorc
FROM    Ogrenciler o
INNER JOIN Tahakkuklar t ON t.OgrenciID = o.OgrenciID
LEFT  JOIN (SELECT TahakkukID, SUM(Tutar) AS Odenen
            FROM Odemeler GROUP BY TahakkukID) p ON p.TahakkukID = t.TahakkukID
GROUP BY o.OgrenciID, o.Ad, o.Soyad, o.VeliTelefon
HAVING  SUM(t.Tutar - ISNULL(p.Odenen, 0)) > 0
ORDER BY KalanBorc DESC;
GO

/* ---------------------------------------------------------------------
   S5 - Dönemlere göre tahsilat istatistikleri
   İhtiyaç : Muhasebe raporu (aylık gelir analizi)
   Yapılar : INNER JOIN, GROUP BY, SUM, AVG, MIN, MAX, COUNT
   --------------------------------------------------------------------- */
SELECT  t.Donem,
        COUNT(p.OdemeID)          AS OdemeAdedi,
        SUM(p.Tutar)              AS ToplamTahsilat,
        CAST(AVG(p.Tutar) AS DECIMAL(10,2)) AS OrtalamaOdeme,
        MIN(p.Tutar)              AS EnDusukOdeme,
        MAX(p.Tutar)              AS EnYuksekOdeme,
        MIN(p.OdemeTarihi)        AS IlkOdeme,
        MAX(p.OdemeTarihi)        AS SonOdeme
FROM    Odemeler p
INNER JOIN Tahakkuklar t ON t.TahakkukID = p.TahakkukID
GROUP BY t.Donem
ORDER BY t.Donem;
GO

/* ---------------------------------------------------------------------
   S6 - Toplam ödemesi, öğrenci başı ortalama ödemenin üzerinde olanlar
   İhtiyaç : Düzenli ödeme yapan öğrencilerin belirlenmesi
   Yapılar : İç içe alt sorgu (HAVING içinde AVG alt sorgusu), GROUP BY
   --------------------------------------------------------------------- */
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, SUM(p.Tutar) AS ToplamOdeme
FROM    Ogrenciler o
JOIN    Tahakkuklar t ON t.OgrenciID = o.OgrenciID
JOIN    Odemeler    p ON p.TahakkukID = t.TahakkukID
GROUP BY o.OgrenciID, o.Ad, o.Soyad
HAVING  SUM(p.Tutar) > (SELECT AVG(OgrenciToplam)
                        FROM (SELECT SUM(p2.Tutar) AS OgrenciToplam
                              FROM Odemeler p2 JOIN Tahakkuklar t2 ON t2.TahakkukID = p2.TahakkukID
                              GROUP BY t2.OgrenciID) x)
ORDER BY ToplamOdeme DESC;
GO

/* ---------------------------------------------------------------------
   S7 - Kaydı yapılmış ancak henüz yatağa yerleştirilmemiş öğrenciler
   İhtiyaç : Öğrenci kayıt ve yerleştirme işlemleri (bekleme listesi)
   Yapılar : LEFT JOIN + IS NULL (anti join), WHERE, ORDER BY
   --------------------------------------------------------------------- */
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad,
        CASE o.Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END AS Cinsiyet,
        u.UniversiteAdi, o.KayitTarihi,
        DATEDIFF(DAY, o.KayitTarihi, CAST(GETDATE() AS DATE)) AS BeklemeGun
FROM    Ogrenciler o
JOIN    Universiteler u ON u.UniversiteID = o.UniversiteID
LEFT JOIN Yerlestirmeler yr ON yr.OgrenciID = o.OgrenciID
WHERE   yr.YerlestirmeID IS NULL AND o.Durum = N'Aktif'
ORDER BY o.KayitTarihi;
GO

/* ---------------------------------------------------------------------
   S8 - Cinsiyete göre uygun boş yataklar (en ucuzdan pahalıya)
   İhtiyaç : Yeni öğrenci için yatak seçimi
   Yapılar : INNER JOIN (4 tablo), koşullu sorgulama (AND, değişken), ORDER BY
   --------------------------------------------------------------------- */
DECLARE @Cinsiyet CHAR(1) = 'K';
SELECT  b.BlokAdi, od.OdaNo, od.Kat, y.YatakNo, y.YatakID, t.TipAdi, t.AylikUcret
FROM    Yataklar y
JOIN    Odalar     od ON od.OdaID   = y.OdaID
JOIN    Bloklar    b  ON b.BlokID   = od.BlokID
JOIN    OdaTipleri t  ON t.OdaTipID = od.OdaTipID
WHERE   y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = @Cinsiyet
ORDER BY t.AylikUcret, b.BlokAdi, od.OdaNo, y.YatakNo;
GO

/* ---------------------------------------------------------------------
   S9 - Şu anda yurt dışında olan öğrenciler ve izin durumları
   İhtiyaç : Giriş-çıkış takibi / gece yoklaması
   Yapılar : İlişkili (correlated) alt sorgu, EXISTS, CASE, ORDER BY
   --------------------------------------------------------------------- */
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, o.Telefon, g.HareketZamani AS CikisZamani, g.Kapi,
        CASE WHEN EXISTS (SELECT 1 FROM Izinler z
                          WHERE z.OgrenciID = o.OgrenciID AND z.Durum = N'Onaylandı'
                            AND CAST(GETDATE() AS DATE) BETWEEN z.BaslangicTarihi AND z.BitisTarihi)
             THEN N'İzinli' ELSE N'İzinsiz' END AS IzinDurumu
FROM    Ogrenciler o
JOIN    GirisCikislar g ON g.OgrenciID = o.OgrenciID
WHERE   o.Durum = N'Aktif'
  AND   g.HareketTipi = N'Çıkış'
  AND   g.HareketZamani = (SELECT MAX(g2.HareketZamani) FROM GirisCikislar g2 WHERE g2.OgrenciID = o.OgrenciID)
ORDER BY IzinDurumu DESC, g.HareketZamani;
GO

/* ---------------------------------------------------------------------
   S10 - Personel görev performansı (en az bir görevi olanlar)
   İhtiyaç : Yurt personelinin ve görevlerinin yönetilmesi
   Yapılar : INNER + LEFT JOIN, GROUP BY, HAVING, COUNT, SUM, AVG
   --------------------------------------------------------------------- */
SELECT  p.Ad + N' ' + p.Soyad AS Personel, u.UnvanAdi,
        COUNT(g.GorevID) AS ToplamGorev,
        SUM(CASE WHEN g.Durum = N'Tamamlandı' THEN 1 ELSE 0 END) AS Tamamlanan,
        SUM(CASE WHEN g.Durum IN (N'Atandı', N'Devam Ediyor') AND g.SonTarih < CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END) AS Geciken,
        CAST(AVG(CASE WHEN g.Durum = N'Tamamlandı' THEN DATEDIFF(DAY, g.AtamaTarihi, g.TamamlanmaTarihi) * 1.0 END) AS DECIMAL(5,1)) AS OrtTamamlanmaGun
FROM    Personeller p
INNER JOIN Unvanlar u ON u.UnvanID = p.UnvanID
LEFT  JOIN PersonelGorevleri g ON g.PersonelID = p.PersonelID
GROUP BY p.PersonelID, p.Ad, p.Soyad, u.UnvanAdi   -- aynı adlı iki personel birleşmesin
HAVING  COUNT(g.GorevID) >= 1
ORDER BY ToplamGorev DESC, Tamamlanan DESC;
GO

/* ---------------------------------------------------------------------
   S11 - Birden fazla izin talebinde bulunan öğrenciler
   İhtiyaç : İzin işlemlerinin takibi
   Yapılar : INNER JOIN, GROUP BY, HAVING, COUNT, SUM, MAX
   --------------------------------------------------------------------- */
SELECT  o.Ad + N' ' + o.Soyad AS AdSoyad,
        COUNT(*) AS TalepSayisi,
        SUM(CASE WHEN z.Durum = N'Onaylandı' THEN DATEDIFF(DAY, z.BaslangicTarihi, z.BitisTarihi) + 1 ELSE 0 END) AS ToplamIzinGun,
        MAX(z.TalepTarihi) AS SonTalep
FROM    Izinler z
INNER JOIN Ogrenciler o ON o.OgrenciID = z.OgrenciID
GROUP BY o.OgrenciID, o.Ad, o.Soyad   -- aynı adlı iki öğrenci birleşmesin
HAVING  COUNT(*) > 1
ORDER BY TalepSayisi DESC;
GO

/* ---------------------------------------------------------------------
   S12 - Üniversitelere göre öğrenci sayısı ve yaş ortalaması
   İhtiyaç : İstatistik / raporlama
   Yapılar : LEFT JOIN, GROUP BY, COUNT, AVG, MIN, MAX, ORDER BY
   --------------------------------------------------------------------- */
SELECT  u.UniversiteAdi, u.Sehir,
        COUNT(o.OgrenciID) AS OgrenciSayisi,
        CAST(AVG(DATEDIFF(DAY, o.DogumTarihi, GETDATE()) / 365.25) AS DECIMAL(4,1)) AS YasOrtalamasi,
        MIN(o.SinifDuzeyi) AS MinSinif, MAX(o.SinifDuzeyi) AS MaxSinif
FROM    Universiteler u
LEFT JOIN Ogrenciler o ON o.UniversiteID = u.UniversiteID AND o.Durum = N'Aktif'
GROUP BY u.UniversiteAdi, u.Sehir
ORDER BY OgrenciSayisi DESC, u.UniversiteAdi;
GO

/* ---------------------------------------------------------------------
   S13 - Oda değişikliği geçmişi (eski ve yeni konum)
   İhtiyaç : Öğrencilerin oda değişikliği işlemleri
   Yapılar : Aynı tablolara iki kez JOIN (takma ad), LEFT JOIN, ORDER BY
   --------------------------------------------------------------------- */
SELECT  d.DegisiklikTarihi, o.Ad + N' ' + o.Soyad AS Ogrenci,
        be.BlokAdi + N'-' + oe.OdaNo + N'/' + ye.YatakNo AS EskiKonum,
        bn.BlokAdi + N'-' + oy.OdaNo + N'/' + yn.YatakNo AS YeniKonum,
        d.Gerekce, p.Ad + N' ' + p.Soyad AS OnaylayanPersonel
FROM    OdaDegisiklikleri d
JOIN    Ogrenciler o  ON o.OgrenciID = d.OgrenciID
JOIN    Yataklar  ye  ON ye.YatakID  = d.EskiYatakID
JOIN    Odalar    oe  ON oe.OdaID    = ye.OdaID
JOIN    Bloklar   be  ON be.BlokID   = oe.BlokID
JOIN    Yataklar  yn  ON yn.YatakID  = d.YeniYatakID
JOIN    Odalar    oy  ON oy.OdaID    = yn.OdaID
JOIN    Bloklar   bn  ON bn.BlokID   = oy.BlokID
LEFT JOIN Personeller p ON p.PersonelID = d.PersonelID
ORDER BY d.DegisiklikTarihi DESC;
GO

/* ---------------------------------------------------------------------
   S14 - Son ödeme tarihi geçmiş (gecikmiş) tahakkuklar
   İhtiyaç : Gecikmiş ödemelerin takibi
   Yapılar : INNER JOIN, alt sorgu (SELECT listesinde), WHERE, ORDER BY
   --------------------------------------------------------------------- */
SELECT  o.Ad + N' ' + o.Soyad AS AdSoyad, t.Donem, t.Tutar,
        t.Tutar - ISNULL((SELECT SUM(p.Tutar) FROM Odemeler p WHERE p.TahakkukID = t.TahakkukID), 0) AS KalanBorc,
        t.SonOdemeTarihi,
        DATEDIFF(DAY, t.SonOdemeTarihi, CAST(GETDATE() AS DATE)) AS GecikmeGun, t.Durum
FROM    Tahakkuklar t
INNER JOIN Ogrenciler o ON o.OgrenciID = t.OgrenciID
WHERE   t.Durum <> N'Ödendi' AND t.SonOdemeTarihi < CAST(GETDATE() AS DATE)
ORDER BY GecikmeGun DESC, AdSoyad;
GO

/* ---------------------------------------------------------------------
   S15 - En pahalı oda tipinde kalan öğrenciler
   İhtiyaç : Oda tipi / ücret analizi
   Yapılar : Alt sorgu (WHERE içinde MAX), INNER JOIN, ORDER BY
   --------------------------------------------------------------------- */
SELECT  v.AdSoyad, v.BlokAdi, v.OdaNo, v.OdaTipi, v.AylikUcret
FROM    vw_AktifYerlesimler v
WHERE   v.AylikUcret = (SELECT MAX(t.AylikUcret)
                        FROM OdaTipleri t
                        WHERE t.OdaTipID IN (SELECT od.OdaTipID FROM Odalar od JOIN Yataklar y ON y.OdaID = od.OdaID
                                             WHERE y.Durum = N'Dolu'))
ORDER BY v.BlokAdi, v.OdaNo;
GO

/* ---------------------------------------------------------------------
   S16 - Yurttan ayrılan öğrencilerin konaklama süresi ve toplam ödemesi
   İhtiyaç : Yurttan ayrılma işlemleri raporu
   Yapılar : INNER JOIN, alt sorgular, MIN, SUM, DATEDIFF
   --------------------------------------------------------------------- */
SELECT  o.Ad + N' ' + o.Soyad AS AdSoyad, a.AyrilisTarihi, a.AyrilisNedeni,
        (SELECT MIN(BaslangicTarihi) FROM Yerlestirmeler y WHERE y.OgrenciID = o.OgrenciID) AS IlkGiris,
        DATEDIFF(DAY, (SELECT MIN(BaslangicTarihi) FROM Yerlestirmeler y WHERE y.OgrenciID = o.OgrenciID), a.AyrilisTarihi) AS KalinanGun,
        (SELECT SUM(p.Tutar) FROM Odemeler p JOIN Tahakkuklar t ON t.TahakkukID = p.TahakkukID
         WHERE t.OgrenciID = o.OgrenciID) AS ToplamOdeme,
        pr.Ad + N' ' + pr.Soyad AS IslemiYapan
FROM    Ayrilislar a
INNER JOIN Ogrenciler o ON o.OgrenciID = a.OgrenciID
LEFT  JOIN Personeller pr ON pr.PersonelID = a.IslemiYapanPersonelID
ORDER BY a.AyrilisTarihi;
GO
