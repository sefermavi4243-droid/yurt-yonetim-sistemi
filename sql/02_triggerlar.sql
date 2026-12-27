-- Hata kodları: 5000x oda/yatak, 5001x yerleştirme, 5002x ödeme, 5003x öğrenci,
--               5004x giriş-çıkış, 5005x izin, 5006x ayrılış, 5007x personel
USE YurtYonetimDB;
GO

-- ODALAR / YATAKLAR

/* T1 - trg_Odalar_Insert (AFTER INSERT)
   - Oda katı bloğun kat sayısını aşamaz (iş kuralı)
   - Oda tipi kapasitesi kadar yatak OTOMATİK oluşturulur (ilişkili veri)
   - İşlem geçmişine yazılır                                            */
CREATE TRIGGER trg_Odalar_Insert ON Odalar
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN Bloklar b ON b.BlokID = i.BlokID WHERE i.Kat > b.KatSayisi)
    BEGIN
        THROW 50001, N'Oda katı, bloğun kat sayısından büyük olamaz.', 1;
    END

    INSERT INTO Yataklar (OdaID, YatakNo, Durum)
    SELECT i.OdaID, CHAR(64 + n.n), CASE WHEN i.Durum = N'Bakımda' THEN N'Arızalı' ELSE N'Boş' END
    FROM   inserted i
    JOIN   OdaTipleri t ON t.OdaTipID = i.OdaTipID
    JOIN   (VALUES (1),(2),(3),(4),(5),(6)) n(n) ON n.n <= t.Kapasite;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Odalar', 'INSERT', i.OdaID,
           CONCAT(b.BlokAdi, N' blok ', i.OdaNo, N' nolu oda eklendi; ', t.Kapasite, N' yatak otomatik oluşturuldu.')
    FROM   inserted i
    JOIN   Bloklar b    ON b.BlokID = i.BlokID
    JOIN   OdaTipleri t ON t.OdaTipID = i.OdaTipID;
END
GO

/* T2 - trg_Odalar_Update (AFTER UPDATE)
   - Oda tipi (kapasite) sonradan değiştirilemez
   - İçinde öğrenci kalan oda bakıma alınamaz
   - Bakıma alınan odanın boş yatakları 'Arızalı', bakımdan çıkan odanın
     yatakları tekrar 'Boş' yapılır (ilişkili verilerin otomatik güncellenmesi) */
CREATE TRIGGER trg_Odalar_Update ON Odalar
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.OdaID = i.OdaID
               WHERE i.OdaTipID <> d.OdaTipID OR i.BlokID <> d.BlokID)
    BEGIN
        THROW 50002, N'Odanın tipi veya bloğu değiştirilemez. Yeni oda tanımlayınız.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.OdaID = i.OdaID
               JOIN Yataklar y ON y.OdaID = i.OdaID
               WHERE i.Durum = N'Bakımda' AND d.Durum = N'Aktif' AND y.Durum = N'Dolu')
    BEGIN
        THROW 50003, N'İçinde öğrenci kalan oda bakıma alınamaz. Önce öğrencileri başka odaya taşıyınız.', 1;
    END

    UPDATE y SET Durum = N'Arızalı'
    FROM   Yataklar y
    JOIN   inserted i ON i.OdaID = y.OdaID
    JOIN   deleted  d ON d.OdaID = i.OdaID
    WHERE  i.Durum = N'Bakımda' AND d.Durum = N'Aktif' AND y.Durum = N'Boş';

    UPDATE y SET Durum = N'Boş'
    FROM   Yataklar y
    JOIN   inserted i ON i.OdaID = y.OdaID
    JOIN   deleted  d ON d.OdaID = i.OdaID
    WHERE  i.Durum = N'Aktif' AND d.Durum = N'Bakımda' AND y.Durum = N'Arızalı';

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Odalar', 'UPDATE', i.OdaID, CONCAT(i.OdaNo, N' nolu oda durumu: ', d.Durum, N' -> ', i.Durum)
    FROM   inserted i JOIN deleted d ON d.OdaID = i.OdaID
    WHERE  i.Durum <> d.Durum;
END
GO

/* T3 - trg_Yataklar_Insert (AFTER INSERT)
   - Bir odadaki yatak sayısı oda tipinin kapasitesini aşamaz          */
CREATE TRIGGER trg_Yataklar_Insert ON Yataklar
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM  (SELECT DISTINCT OdaID FROM inserted) i
               JOIN  Odalar od     ON od.OdaID = i.OdaID
               JOIN  OdaTipleri t  ON t.OdaTipID = od.OdaTipID
               WHERE (SELECT COUNT(*) FROM Yataklar y WHERE y.OdaID = i.OdaID) > t.Kapasite)
    BEGIN
        THROW 50004, N'Odaya, oda tipinin kapasitesinden fazla yatak eklenemez.', 1;
    END
END
GO

/* T4 - trg_Yataklar_Update (AFTER UPDATE)
   - Yatak durumu, aktif yerleştirme bilgisi ile tutarlı olmak zorundadır */
CREATE TRIGGER trg_Yataklar_Update ON Yataklar
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
               WHERE i.Durum <> N'Dolu'
                 AND EXISTS (SELECT 1 FROM Yerlestirmeler yr WHERE yr.YatakID = i.YatakID AND yr.BitisTarihi IS NULL))
    BEGIN
        THROW 50005, N'Öğrenci kalan bir yatağın durumu Boş/Arızalı yapılamaz.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               WHERE i.Durum = N'Dolu'
                 AND NOT EXISTS (SELECT 1 FROM Yerlestirmeler yr WHERE yr.YatakID = i.YatakID AND yr.BitisTarihi IS NULL))
    BEGIN
        THROW 50006, N'Yerleştirme yapılmadan yatak Dolu olarak işaretlenemez.', 1;
    END
END
GO

-- YERLEŞTİRMELER

/* T5 - trg_Yerlestirmeler_Insert (AFTER INSERT)
   - Öğrenci aktif olmalı, yatak boş olmalı, oda bakımda olmamalı
   - Öğrencinin cinsiyeti blok cinsiyeti ile aynı olmalı
   - Yatak durumu otomatik 'Dolu' yapılır, log tutulur                  */
CREATE TRIGGER trg_Yerlestirmeler_Insert ON Yerlestirmeler
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID WHERE o.Durum <> N'Aktif')
    BEGIN
        THROW 50010, N'Yurttan ayrılmış öğrenci yerleştirilemez.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i WHERE i.BitisTarihi IS NOT NULL)
    BEGIN
        THROW 50011, N'Yeni yerleştirme kaydı bitiş tarihi ile oluşturulamaz.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN Yataklar y ON y.YatakID = i.YatakID WHERE y.Durum <> N'Boş')
    BEGIN
        THROW 50012, N'Seçilen yatak boş değil (dolu veya arızalı).', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               JOIN Yataklar y  ON y.YatakID = i.YatakID
               JOIN Odalar od   ON od.OdaID  = y.OdaID
               WHERE od.Durum <> N'Aktif')
    BEGIN
        THROW 50013, N'Bakımdaki odaya yerleştirme yapılamaz.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID
               JOIN Yataklar y   ON y.YatakID   = i.YatakID
               JOIN Odalar od    ON od.OdaID    = y.OdaID
               JOIN Bloklar b    ON b.BlokID    = od.BlokID
               WHERE b.Cinsiyet <> o.Cinsiyet)
    BEGIN
        THROW 50014, N'Öğrencinin cinsiyeti ile bloğun cinsiyeti uyuşmuyor.', 1;
    END

    UPDATE y SET Durum = N'Dolu'
    FROM   Yataklar y JOIN inserted i ON i.YatakID = y.YatakID;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Yerlestirmeler', 'INSERT', i.YerlestirmeID,
           CONCAT(o.Ad, N' ', o.Soyad, N' -> ', b.BlokAdi, N' blok ', od.OdaNo, N'-', y.YatakNo, N' yatağına yerleştirildi.')
    FROM   inserted i
    JOIN   Ogrenciler o ON o.OgrenciID = i.OgrenciID
    JOIN   Yataklar y   ON y.YatakID   = i.YatakID
    JOIN   Odalar od    ON od.OdaID    = y.OdaID
    JOIN   Bloklar b    ON b.BlokID    = od.BlokID;
END
GO

/* T6 - trg_Yerlestirmeler_Update (AFTER UPDATE)
   - Öğrenci / yatak alanları değiştirilemez (oda değişikliği SP'si kullanılır)
   - Sonlanmış yerleştirme yeniden açılamaz
   - Yerleştirme sonlandığında yatak otomatik 'Boş' yapılır             */
CREATE TRIGGER trg_Yerlestirmeler_Update ON Yerlestirmeler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.YerlestirmeID = i.YerlestirmeID
               WHERE i.OgrenciID <> d.OgrenciID OR i.YatakID <> d.YatakID)
    BEGIN
        THROW 50015, N'Yerleştirmenin öğrenci veya yatak bilgisi değiştirilemez. Oda değişikliği işlemini kullanınız.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.YerlestirmeID = i.YerlestirmeID
               WHERE d.BitisTarihi IS NOT NULL
                 AND (i.BitisTarihi IS NULL OR i.BitisTarihi <> d.BitisTarihi OR i.BaslangicTarihi <> d.BaslangicTarihi))
    BEGIN
        THROW 50016, N'Sonlanmış bir yerleştirme kaydı değiştirilemez.', 1;
    END

    UPDATE y SET Durum = N'Boş'
    FROM   Yataklar y
    JOIN   inserted i ON i.YatakID = y.YatakID
    JOIN   deleted  d ON d.YerlestirmeID = i.YerlestirmeID
    WHERE  d.BitisTarihi IS NULL AND i.BitisTarihi IS NOT NULL;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Yerlestirmeler', 'UPDATE', i.YerlestirmeID,
           CONCAT(N'Öğrenci #', i.OgrenciID, N' yerleştirmesi ', CONVERT(CHAR(10), i.BitisTarihi, 104),
                  N' tarihinde sonlandı; yatak #', i.YatakID, N' boşaltıldı.')
    FROM   inserted i JOIN deleted d ON d.YerlestirmeID = i.YerlestirmeID
    WHERE  d.BitisTarihi IS NULL AND i.BitisTarihi IS NOT NULL;
END
GO

/* T7 - trg_Yerlestirmeler_Delete (AFTER DELETE)
   - Konaklama geçmişi silinemez                                         */
CREATE TRIGGER trg_Yerlestirmeler_Delete ON Yerlestirmeler
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
    BEGIN
        THROW 50017, N'Yerleştirme (konaklama) geçmişi silinemez.', 1;
    END
END
GO

-- TAHAKKUK / ÖDEME

/* T8 - trg_Odemeler_Insert (AFTER INSERT)
   - Toplam ödeme, tahakkuk tutarını aşamaz (fazla ödeme engellenir)
   - Tahakkuk durumu otomatik güncellenir (Ödenmedi/Kısmi Ödendi/Ödendi) */
CREATE TRIGGER trg_Odemeler_Insert ON Odemeler
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1
               FROM   Tahakkuklar t
               JOIN   (SELECT DISTINCT TahakkukID FROM inserted) i ON i.TahakkukID = t.TahakkukID
               CROSS APPLY (SELECT SUM(o.Tutar) AS Toplam FROM Odemeler o WHERE o.TahakkukID = t.TahakkukID) p
               WHERE  p.Toplam > t.Tutar)
    BEGIN
        THROW 50020, N'Ödeme tutarı, tahakkukun kalan borcundan fazla olamaz.', 1;
    END

    UPDATE t
    SET    Durum = CASE WHEN p.Toplam >= t.Tutar THEN N'Ödendi'
                        WHEN p.Toplam > 0        THEN N'Kısmi Ödendi'
                        ELSE N'Ödenmedi' END
    FROM   Tahakkuklar t
    JOIN   (SELECT DISTINCT TahakkukID FROM inserted) i ON i.TahakkukID = t.TahakkukID
    CROSS APPLY (SELECT ISNULL(SUM(o.Tutar), 0) AS Toplam FROM Odemeler o WHERE o.TahakkukID = t.TahakkukID) p;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Odemeler', 'INSERT', i.OdemeID,
           CONCAT(i.MakbuzNo, N': ', t.Donem, N' dönemi için ', FORMAT(i.Tutar, 'N2', 'tr-TR'), N' TL ödeme alındı (', i.OdemeYontemi, N').')
    FROM   inserted i JOIN Tahakkuklar t ON t.TahakkukID = i.TahakkukID;
END
GO

/* T9 - trg_Odemeler_Update (AFTER UPDATE)
   - Mali kayıt olan ödemeler güncellenemez (iptal edip yeniden girilir) */
CREATE TRIGGER trg_Odemeler_Update ON Odemeler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted)
    BEGIN
        THROW 50021, N'Ödeme kayıtları güncellenemez. Hatalı ödemeyi iptal edip yeniden giriniz.', 1;
    END
END
GO

/* T10 - trg_Odemeler_Delete (AFTER DELETE)
   - Ödeme iptalinde tahakkuk durumu yeniden hesaplanır ve iptal loglanır */
CREATE TRIGGER trg_Odemeler_Delete ON Odemeler
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE t
    SET    Durum = CASE WHEN p.Toplam >= t.Tutar THEN N'Ödendi'
                        WHEN p.Toplam > 0        THEN N'Kısmi Ödendi'
                        ELSE N'Ödenmedi' END
    FROM   Tahakkuklar t
    JOIN   (SELECT DISTINCT TahakkukID FROM deleted) d ON d.TahakkukID = t.TahakkukID
    CROSS APPLY (SELECT ISNULL(SUM(o.Tutar), 0) AS Toplam FROM Odemeler o WHERE o.TahakkukID = t.TahakkukID) p;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Odemeler', 'DELETE', d.OdemeID,
           CONCAT(d.MakbuzNo, N' numaralı ', FORMAT(d.Tutar, 'N2', 'tr-TR'), N' TL tutarındaki ödeme iptal edildi.')
    FROM   deleted d;
END
GO

/* T11 - trg_Tahakkuklar_Update (AFTER UPDATE)
   - Tahakkuk tutarı, yapılmış ödemelerin altına düşürülemez
   - Durum alanı her güncellemede ödemelere göre yeniden hesaplanır
     (elle tutarsız durum girilmesi engellenir)                         */
CREATE TRIGGER trg_Tahakkuklar_Update ON Tahakkuklar
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.TahakkukID = i.TahakkukID
               WHERE i.OgrenciID <> d.OgrenciID OR i.Donem <> d.Donem)
    BEGIN
        THROW 50022, N'Tahakkukun öğrencisi veya dönemi değiştirilemez.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               CROSS APPLY (SELECT ISNULL(SUM(o.Tutar), 0) AS Toplam FROM Odemeler o WHERE o.TahakkukID = i.TahakkukID) p
               WHERE i.Tutar < p.Toplam)
    BEGIN
        THROW 50023, N'Tahakkuk tutarı, yapılmış ödemelerin toplamından az olamaz.', 1;
    END

    UPDATE t
    SET    Durum = CASE WHEN p.Toplam >= t.Tutar THEN N'Ödendi'
                        WHEN p.Toplam > 0        THEN N'Kısmi Ödendi'
                        ELSE N'Ödenmedi' END
    FROM   Tahakkuklar t
    JOIN   inserted i ON i.TahakkukID = t.TahakkukID
    CROSS APPLY (SELECT ISNULL(SUM(o.Tutar), 0) AS Toplam FROM Odemeler o WHERE o.TahakkukID = t.TahakkukID) p;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Tahakkuklar', 'UPDATE', i.TahakkukID,
           CONCAT(i.Donem, N' tahakkuk tutarı ', d.Tutar, N' -> ', i.Tutar, N' olarak değiştirildi.')
    FROM   inserted i JOIN deleted d ON d.TahakkukID = i.TahakkukID
    WHERE  i.Tutar <> d.Tutar;
END
GO

-- ÖĞRENCİLER

/* T12 - trg_Ogrenciler_Delete (INSTEAD OF DELETE)
   - Geçmiş kaydı olan öğrencinin silinmesi engellenir
   - Kaydı olmayan (yanlış girilmiş) öğrenci silinir ve loglanır        */
CREATE TRIGGER trg_Ogrenciler_Delete ON Ogrenciler
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM deleted d
               WHERE EXISTS (SELECT 1 FROM Yerlestirmeler x WHERE x.OgrenciID = d.OgrenciID)
                  OR EXISTS (SELECT 1 FROM Tahakkuklar   x WHERE x.OgrenciID = d.OgrenciID)
                  OR EXISTS (SELECT 1 FROM Izinler       x WHERE x.OgrenciID = d.OgrenciID)
                  OR EXISTS (SELECT 1 FROM GirisCikislar x WHERE x.OgrenciID = d.OgrenciID)
                  OR EXISTS (SELECT 1 FROM Ayrilislar    x WHERE x.OgrenciID = d.OgrenciID))
    BEGIN
        THROW 50030, N'Geçmiş kaydı (yerleştirme, ödeme, izin vb.) olan öğrenci silinemez. Yurttan ayrılış işlemi yapınız.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Ogrenciler', 'DELETE', d.OgrenciID, CONCAT(d.Ad, N' ', d.Soyad, N' (', d.TCKimlikNo, N') kaydı silindi.')
    FROM   deleted d;

    DELETE o FROM Ogrenciler o JOIN deleted d ON d.OgrenciID = o.OgrenciID;
END
GO

/* T13 - trg_Ogrenciler_Update (AFTER UPDATE)
   - Ayrılmış öğrenci tekrar aktif yapılamaz
   - Öğrenci, ayrılış kaydı olmadan 'Ayrıldı' yapılamaz
   - Yurtta kalan öğrencinin cinsiyeti değiştirilemez
   - Durum ve iletişim değişiklikleri loglanır                          */
CREATE TRIGGER trg_Ogrenciler_Update ON Ogrenciler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.OgrenciID = i.OgrenciID
               WHERE d.Durum = N'Ayrıldı' AND i.Durum = N'Aktif')
    BEGIN
        THROW 50031, N'Yurttan ayrılmış öğrenci tekrar aktif yapılamaz; yeni kayıt açılmalıdır.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.OgrenciID = i.OgrenciID
               WHERE d.Durum = N'Aktif' AND i.Durum = N'Ayrıldı'
                 AND NOT EXISTS (SELECT 1 FROM Ayrilislar a WHERE a.OgrenciID = i.OgrenciID))
    BEGIN
        THROW 50032, N'Öğrencinin durumu doğrudan değiştirilemez; yurttan ayrılış işlemi kullanılmalıdır.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.OgrenciID = i.OgrenciID
               WHERE i.Cinsiyet <> d.Cinsiyet
                 AND EXISTS (SELECT 1 FROM Yerlestirmeler y WHERE y.OgrenciID = i.OgrenciID AND y.BitisTarihi IS NULL))
    BEGIN
        THROW 50033, N'Yurtta kalan öğrencinin cinsiyet bilgisi değiştirilemez.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Ogrenciler', 'UPDATE', i.OgrenciID,
           CONCAT(i.Ad, N' ', i.Soyad, N' bilgileri güncellendi',
                  CASE WHEN i.Durum    <> d.Durum    THEN CONCAT(N'; durum: ', d.Durum, N' -> ', i.Durum) ELSE N'' END,
                  CASE WHEN i.Telefon  <> d.Telefon  THEN CONCAT(N'; telefon: ', d.Telefon, N' -> ', i.Telefon) ELSE N'' END,
                  CASE WHEN i.Eposta   <> d.Eposta   THEN CONCAT(N'; e-posta: ', d.Eposta, N' -> ', i.Eposta) ELSE N'' END,
                  N'.')
    FROM   inserted i JOIN deleted d ON d.OgrenciID = i.OgrenciID;
END
GO

-- GİRİŞ - ÇIKIŞ

/* T14 - trg_GirisCikislar_Insert (AFTER INSERT)
   - Yalnızca yurtta aktif kalan öğrenci için hareket girilebilir
   - Art arda iki 'Giriş' veya iki 'Çıkış' girilemez
   - Gelecek zamanlı hareket girilemez                                  */
CREATE TRIGGER trg_GirisCikislar_Insert ON GirisCikislar
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID
               WHERE o.Durum <> N'Aktif'
                  OR NOT EXISTS (SELECT 1 FROM Yerlestirmeler y WHERE y.OgrenciID = i.OgrenciID AND y.BitisTarihi IS NULL))
    BEGIN
        THROW 50040, N'Giriş-çıkış kaydı yalnızca yurtta aktif olarak kalan öğrenciler için yapılabilir.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i WHERE i.HareketZamani > DATEADD(MINUTE, 5, SYSDATETIME()))
    BEGIN
        THROW 50041, N'Gelecek zamanlı giriş-çıkış kaydı yapılamaz.', 1;
    END

    IF EXISTS (SELECT 1
               FROM inserted i
               CROSS APPLY (SELECT TOP (1) g.HareketTipi
                            FROM   GirisCikislar g
                            WHERE  g.OgrenciID = i.OgrenciID
                              AND (g.HareketZamani < i.HareketZamani
                                   OR (g.HareketZamani = i.HareketZamani AND g.HareketID < i.HareketID))
                            ORDER BY g.HareketZamani DESC, g.HareketID DESC) onceki
               WHERE onceki.HareketTipi = i.HareketTipi)
    BEGIN
        THROW 50042, N'Öğrencinin bir önceki hareketi ile aynı tipte hareket girilemez (art arda iki giriş veya iki çıkış).', 1;
    END

    IF EXISTS (SELECT 1
               FROM inserted i
               CROSS APPLY (SELECT TOP (1) g.HareketTipi
                            FROM   GirisCikislar g
                            WHERE  g.OgrenciID = i.OgrenciID
                              AND (g.HareketZamani > i.HareketZamani
                                   OR (g.HareketZamani = i.HareketZamani AND g.HareketID > i.HareketID))
                            ORDER BY g.HareketZamani, g.HareketID) sonraki
               WHERE sonraki.HareketTipi = i.HareketTipi)
    BEGIN
        THROW 50042, N'Öğrencinin bir önceki hareketi ile aynı tipte hareket girilemez (art arda iki giriş veya iki çıkış).', 1;
    END
END
GO

/* T15 - trg_GirisCikislar_UpdateDelete (AFTER UPDATE, DELETE)
   - Güvenlik kaydı niteliğindeki hareketler değiştirilemez/silinemez   */
CREATE TRIGGER trg_GirisCikislar_UpdateDelete ON GirisCikislar
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
    BEGIN
        THROW 50043, N'Giriş-çıkış kayıtları değiştirilemez veya silinemez.', 1;
    END
END
GO

-- İZİNLER

/* T16 - trg_Izinler_Insert (AFTER INSERT)
   - Yalnızca yurtta kalan aktif öğrenci izin talep edebilir
   - Aynı öğrencinin reddedilmemiş izinleri ile tarih çakışması olamaz  */
CREATE TRIGGER trg_Izinler_Insert ON Izinler
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID
               WHERE o.Durum <> N'Aktif'
                  OR NOT EXISTS (SELECT 1 FROM Yerlestirmeler y WHERE y.OgrenciID = i.OgrenciID AND y.BitisTarihi IS NULL))
    BEGIN
        THROW 50050, N'İzin talebi yalnızca yurtta aktif olarak kalan öğrenciler için oluşturulabilir.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               JOIN Izinler z ON z.OgrenciID = i.OgrenciID AND z.IzinID <> i.IzinID
               WHERE z.Durum <> N'Reddedildi'
                 AND z.BaslangicTarihi <= i.BitisTarihi
                 AND z.BitisTarihi     >= i.BaslangicTarihi)
    BEGIN
        THROW 50051, N'Öğrencinin bu tarihlerle çakışan başka bir izin kaydı var.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Izinler', 'INSERT', i.IzinID,
           CONCAT(o.Ad, N' ', o.Soyad, N' için ', i.IzinTuru, N' izni talep edildi (',
                  CONVERT(CHAR(10), i.BaslangicTarihi, 104), N' - ', CONVERT(CHAR(10), i.BitisTarihi, 104), N').')
    FROM   inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID;
END
GO

/* T17 - trg_Izinler_Update (AFTER UPDATE)
   - Sonuçlanmış (onaylı/reddedilmiş) izin değiştirilemez
   - Onaylanan izinde onaylayan personel zorunlu ve aktif olmalı        */
CREATE TRIGGER trg_Izinler_Update ON Izinler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM deleted d WHERE d.Durum <> N'Beklemede')
    BEGIN
        THROW 50052, N'Sonuçlanmış (onaylanmış/reddedilmiş) izin kaydı değiştirilemez.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i
               LEFT JOIN Personeller p ON p.PersonelID = i.OnaylayanPersonelID
               WHERE i.Durum = N'Onaylandı' AND (p.PersonelID IS NULL OR p.Aktif = 0))
    BEGIN
        THROW 50053, N'İzin onayı için aktif bir personel belirtilmelidir.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Izinler', 'UPDATE', i.IzinID, CONCAT(N'İzin #', i.IzinID, N' durumu: ', d.Durum, N' -> ', i.Durum)
    FROM   inserted i JOIN deleted d ON d.IzinID = i.IzinID
    WHERE  i.Durum <> d.Durum;
END
GO

-- AYRILIŞLAR

/* T18 - trg_Ayrilislar_Insert (AFTER INSERT)
   - Borcu olan öğrenci yurttan ayrılamaz (iş kuralı)
   - Aktif yerleştirme otomatik sonlandırılır -> yatak boşalır (T6)
   - Öğrenci durumu 'Ayrıldı' yapılır, bekleyen izinleri reddedilir     */
CREATE TRIGGER trg_Ayrilislar_Insert ON Ayrilislar
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID WHERE o.Durum <> N'Aktif')
    BEGIN
        THROW 50060, N'Öğrenci zaten yurttan ayrılmış.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN Tahakkuklar t ON t.OgrenciID = i.OgrenciID WHERE t.Durum <> N'Ödendi')
    BEGIN
        THROW 50061, N'Ödenmemiş borcu bulunan öğrencinin yurttan ayrılış işlemi yapılamaz.', 1;
    END

    IF EXISTS (SELECT 1 FROM inserted i JOIN Yerlestirmeler y ON y.OgrenciID = i.OgrenciID
               WHERE y.BitisTarihi IS NULL AND y.BaslangicTarihi > i.AyrilisTarihi)
    BEGIN
        THROW 50062, N'Ayrılış tarihi, yerleştirme başlangıç tarihinden önce olamaz.', 1;
    END

    UPDATE y SET BitisTarihi = i.AyrilisTarihi
    FROM   Yerlestirmeler y JOIN inserted i ON i.OgrenciID = y.OgrenciID
    WHERE  y.BitisTarihi IS NULL;

    UPDATE o SET Durum = N'Ayrıldı'
    FROM   Ogrenciler o JOIN inserted i ON i.OgrenciID = o.OgrenciID;

    UPDATE z SET Durum = N'Reddedildi', OnaylayanPersonelID = i.IslemiYapanPersonelID
    FROM   Izinler z JOIN inserted i ON i.OgrenciID = z.OgrenciID
    WHERE  z.Durum = N'Beklemede';

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Ayrilislar', 'INSERT', i.AyrilisID,
           CONCAT(o.Ad, N' ', o.Soyad, N' yurttan ayrıldı (', i.AyrilisNedeni, N'); yatağı boşaltıldı.')
    FROM   inserted i JOIN Ogrenciler o ON o.OgrenciID = i.OgrenciID;
END
GO

/* T19 - trg_Ayrilislar_UpdateDelete (AFTER UPDATE, DELETE)
   - Ayrılış kayıtları geri alınamaz/değiştirilemez                     */
CREATE TRIGGER trg_Ayrilislar_UpdateDelete ON Ayrilislar
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
    BEGIN
        THROW 50063, N'Ayrılış kayıtları değiştirilemez veya silinemez.', 1;
    END
END
GO

-- PERSONEL / GÖREV

/* T20 - trg_Personeller_Delete (INSTEAD OF DELETE)
   - Personel fiziksel olarak silinmez; pasife alınır (soft delete)     */
CREATE TRIGGER trg_Personeller_Delete ON Personeller
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE p SET Aktif = 0
    FROM   Personeller p JOIN deleted d ON d.PersonelID = p.PersonelID
    WHERE  p.Aktif = 1;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Personeller', 'DELETE', d.PersonelID,
           CONCAT(d.Ad, N' ', d.Soyad, N' silinmek yerine pasife alındı (işlem geçmişi korunur).')
    FROM   deleted d;
END
GO

/* T21 - trg_Personeller_Update (AFTER UPDATE)
   - Açık görevi olan personel pasife alınamaz
   - Maaş değişiklikleri işlem geçmişine yazılır                        */
CREATE TRIGGER trg_Personeller_Update ON Personeller
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.PersonelID = i.PersonelID
               WHERE d.Aktif = 1 AND i.Aktif = 0
                 AND EXISTS (SELECT 1 FROM PersonelGorevleri g
                             WHERE g.PersonelID = i.PersonelID AND g.Durum IN (N'Atandı', N'Devam Ediyor')))
    BEGIN
        THROW 50070, N'Açık (tamamlanmamış) görevi olan personel pasife alınamaz. Görevleri devrediniz.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'Personeller', 'UPDATE', i.PersonelID,
           CONCAT(i.Ad, N' ', i.Soyad, N' maaşı ', FORMAT(d.Maas, 'N2', 'tr-TR'), N' -> ', FORMAT(i.Maas, 'N2', 'tr-TR'), N' TL olarak güncellendi.')
    FROM   inserted i JOIN deleted d ON d.PersonelID = i.PersonelID
    WHERE  i.Maas <> d.Maas;
END
GO

/* T22 - trg_PersonelGorevleri_Insert (AFTER INSERT)
   - Pasif personele görev atanamaz                                     */
CREATE TRIGGER trg_PersonelGorevleri_Insert ON PersonelGorevleri
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN Personeller p ON p.PersonelID = i.PersonelID WHERE p.Aktif = 0)
    BEGIN
        THROW 50071, N'Pasif (işten ayrılmış) personele görev atanamaz.', 1;
    END

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'PersonelGorevleri', 'INSERT', i.GorevID,
           CONCAT(p.Ad, N' ', p.Soyad, N' personeline görev atandı: ', i.GorevTanimi)
    FROM   inserted i JOIN Personeller p ON p.PersonelID = i.PersonelID;
END
GO

/* T23 - trg_PersonelGorevleri_Update (AFTER UPDATE)
   - Tamamlanmış/iptal edilmiş görev değiştirilemez
   - 'Tamamlandı' olan görevin tamamlanma tarihi otomatik atanır        */
CREATE TRIGGER trg_PersonelGorevleri_Update ON PersonelGorevleri
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM deleted d WHERE d.Durum IN (N'Tamamlandı', N'İptal'))
    BEGIN
        THROW 50072, N'Tamamlanmış veya iptal edilmiş görev değiştirilemez.', 1;
    END

    UPDATE g SET TamamlanmaTarihi = CAST(GETDATE() AS DATE)
    FROM   PersonelGorevleri g JOIN inserted i ON i.GorevID = g.GorevID
    WHERE  i.Durum = N'Tamamlandı' AND i.TamamlanmaTarihi IS NULL;

    INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
    SELECT N'PersonelGorevleri', 'UPDATE', i.GorevID, CONCAT(N'Görev #', i.GorevID, N' durumu: ', d.Durum, N' -> ', i.Durum)
    FROM   inserted i JOIN deleted d ON d.GorevID = i.GorevID
    WHERE  i.Durum <> d.Durum;
END
GO

PRINT N'02 - Trigger''lar oluşturuldu.';
GO
