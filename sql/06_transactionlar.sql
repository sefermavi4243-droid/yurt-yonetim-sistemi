USE YurtYonetimDB;
GO
SET NOCOUNT ON;
SET XACT_ABORT OFF;   -- Hata yönetimi TRY/CATCH ile elle yapılacak
GO

-- TR1 - BAŞARILI SENARYO (COMMIT)
-- Bekleme listesindeki erkek öğrenci (19) ve kız öğrenci (39) aynı
-- işlem içinde yerleştirilir ve Aralık dönemi tahakkukları oluşturulur.
-- Tüm adımlar başarılı olduğundan COMMIT edilir.
PRINT N'================ TR1: Toplu yerleştirme (COMMIT) ================';
DECLARE @YatakE INT, @YatakK INT;

SELECT TOP (1) @YatakE = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID JOIN Bloklar b ON b.BlokID = od.BlokID
WHERE y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = 'E' ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo;
SELECT TOP (1) @YatakK = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID JOIN Bloklar b ON b.BlokID = od.BlokID
WHERE y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = 'K' ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo;

DECLARE @BosYatak INT = (SELECT COUNT(*) FROM Yataklar WHERE Durum = N'Boş'),
        @TahSay  INT = (SELECT COUNT(*) FROM Tahakkuklar);
PRINT CONCAT(N'Önce -> Boş yatak sayısı: ', @BosYatak, N', Tahakkuk sayısı: ', @TahSay);

BEGIN TRY
    BEGIN TRANSACTION TR1;

        INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (19, @YatakE);
        INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (39, @YatakK);

        INSERT INTO Tahakkuklar (OgrenciID, Donem, Tutar, SonOdemeTarihi)
        SELECT OgrenciID, '2026-12', AylikUcret, '2026-12-31'
        FROM   vw_AktifYerlesimler WHERE OgrenciID IN (19, 39);

    COMMIT TRANSACTION TR1;
    PRINT N'TR1 COMMIT edildi: iki öğrenci yerleştirildi ve tahakkukları oluşturuldu.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'TR1 ROLLBACK: ', ERROR_MESSAGE());
END CATCH;

SELECT @BosYatak = COUNT(*) FROM Yataklar WHERE Durum = N'Boş';
SELECT @TahSay = COUNT(*) FROM Tahakkuklar;
PRINT CONCAT(N'Sonra -> Boş yatak sayısı: ', @BosYatak, N', Tahakkuk sayısı: ', @TahSay);
SELECT OgrenciID, AdSoyad, BlokAdi, OdaNo, YatakNo, AylikUcret FROM vw_AktifYerlesimler WHERE OgrenciID IN (19, 39);
GO

-- TR2 - HATALI SENARYO (ROLLBACK)
-- Öğrenci 20 (Erkek) doğru bloğa, öğrenci 40 (Kız) yanlışlıkla ERKEK
-- bloğuna yerleştirilmeye çalışılır. Trigger (T5) cinsiyet uyuşmazlığı
-- hatası verir; işlem bütünlüğü için öğrenci 20'nin yerleştirmesi ve
-- tahakkuku da GERİ ALINIR.
PRINT N'================ TR2: Hatalı toplu yerleştirme (ROLLBACK) ================';
DECLARE @YatakE1 INT, @YatakE2 INT;

SELECT TOP (1) @YatakE1 = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID JOIN Bloklar b ON b.BlokID = od.BlokID
WHERE y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = 'E' ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo;
SELECT TOP (1) @YatakE2 = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID JOIN Bloklar b ON b.BlokID = od.BlokID
WHERE y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = 'E' AND y.YatakID <> @YatakE1 ORDER BY b.BlokAdi, od.OdaNo, y.YatakNo;

DECLARE @YerSay INT = (SELECT COUNT(*) FROM Yerlestirmeler),
        @TahSay2 INT = (SELECT COUNT(*) FROM Tahakkuklar);
PRINT CONCAT(N'Önce -> Yerleştirme sayısı: ', @YerSay, N', Tahakkuk sayısı: ', @TahSay2);

BEGIN TRY
    BEGIN TRANSACTION TR2;

        INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (20, @YatakE1);   -- geçerli
        PRINT N'  Adım 1 tamam: öğrenci 20 yerleştirildi (henüz COMMIT edilmedi).';

        INSERT INTO Tahakkuklar (OgrenciID, Donem, Tutar, SonOdemeTarihi)
        SELECT OgrenciID, '2026-12', AylikUcret, '2026-12-31' FROM vw_AktifYerlesimler WHERE OgrenciID = 20;
        PRINT N'  Adım 2 tamam: öğrenci 20 için tahakkuk oluşturuldu.';

        INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (40, @YatakE2);   -- HATA: kız öğrenci erkek blokta
        PRINT N'  Adım 3 tamam (bu satır çalışmamalı).';

    COMMIT TRANSACTION TR2;
END TRY
BEGIN CATCH
    PRINT CONCAT(N'  HATA yakalandı: ', ERROR_MESSAGE());
    PRINT CONCAT(N'  XACT_STATE() = ', XACT_STATE(), N' (-1: işlem commit edilemez durumda)');
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'TR2 ROLLBACK edildi: tüm adımlar geri alındı.';
END CATCH;

SELECT @YerSay = COUNT(*) FROM Yerlestirmeler;
SELECT @TahSay2 = COUNT(*) FROM Tahakkuklar;
PRINT CONCAT(N'Sonra -> Yerleştirme sayısı: ', @YerSay, N', Tahakkuk sayısı: ', @TahSay2);
IF EXISTS (SELECT 1 FROM Yerlestirmeler WHERE OgrenciID = 20)
    PRINT N'Öğrenci 20 yerleşik mi? EVET';
ELSE
    PRINT N'Öğrenci 20 yerleşik mi? HAYIR (geri alındı)';
GO

-- TR3 - HATALI SENARYO (ROLLBACK)
-- Borçlu öğrenci 16 için önce Kasım borcunun bir kısmı ödenir, ardından
-- ayrılış kaydı yapılmaya çalışılır. Kalan borç olduğundan trigger (T18)
-- ayrılışı engeller; aynı işlem içindeki ödeme de geri alınır.
PRINT N'================ TR3: Ödeme + ayrılış (ROLLBACK) ================';
DECLARE @Tahakkuk INT, @OdemeOnce INT, @BorcOnce DECIMAL(10,2);
SELECT @Tahakkuk = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 16 AND Donem = '2026-11';
SELECT @OdemeOnce = COUNT(*) FROM Odemeler;
SELECT @BorcOnce = SUM(Kalan) FROM vw_TahakkukOzet WHERE OgrenciID = 16;
PRINT CONCAT(N'Önce -> Ödeme sayısı: ', @OdemeOnce, N', Öğrenci 16 toplam borç: ', @BorcOnce);

BEGIN TRY
    BEGIN TRANSACTION TR3;

        INSERT INTO Odemeler (TahakkukID, Tutar, OdemeYontemi) VALUES (@Tahakkuk, 2000, N'Nakit');
        PRINT N'  Adım 1 tamam: 2000 TL kısmi ödeme alındı.';

        INSERT INTO Ayrilislar (OgrenciID, AyrilisNedeni, Aciklama) VALUES (16, N'Kendi İsteği', N'TR3 deneme');
        PRINT N'  Adım 2 tamam (bu satır çalışmamalı).';

    COMMIT TRANSACTION TR3;
END TRY
BEGIN CATCH
    PRINT CONCAT(N'  HATA yakalandı: ', ERROR_MESSAGE());
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'TR3 ROLLBACK edildi: ödeme kaydı da geri alındı.';
END CATCH;

DECLARE @OdemeSonra INT = (SELECT COUNT(*) FROM Odemeler),
        @BorcSonra DECIMAL(10,2) = (SELECT SUM(Kalan) FROM vw_TahakkukOzet WHERE OgrenciID = 16),
        @DurumSonra NVARCHAR(10) = (SELECT Durum FROM Ogrenciler WHERE OgrenciID = 16);
PRINT CONCAT(N'Sonra -> Ödeme sayısı: ', @OdemeSonra, N', Öğrenci 16 toplam borç: ', @BorcSonra, N', Öğrenci 16 durumu: ', @DurumSonra);
GO

-- TR4 - SAVE TRANSACTION (KISMİ GERİ ALMA)
-- Öğrenci 15'in iki dönem borcu tek işlemde ödenmek istenir. Kasım
-- ödemesi geçerlidir. Aralık için hatalı (negatif) tutar girilir; CHECK
-- kısıtı hata verir. Sadece kayıt noktasına (savepoint) geri dönülür,
-- Kasım ödemesi korunarak COMMIT edilir.
PRINT N'================ TR4: SAVE TRANSACTION (kısmi ROLLBACK) ================';
DECLARE @TKasim INT, @TAralik INT, @KasimKalan DECIMAL(10,2);
SELECT @TKasim  = TahakkukID, @KasimKalan = Kalan FROM vw_TahakkukOzet WHERE OgrenciID = 15 AND Donem = '2026-11';
SELECT @TAralik = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 15 AND Donem = '2026-12';
SELECT Donem, Tutar, Odenen, Kalan, Durum FROM vw_TahakkukOzet WHERE OgrenciID = 15 AND Donem IN ('2026-11', '2026-12');

BEGIN TRANSACTION TR4;
BEGIN TRY
    INSERT INTO Odemeler (TahakkukID, Tutar, OdemeYontemi) VALUES (@TKasim, @KasimKalan, N'Havale/EFT');
    PRINT CONCAT(N'  Kasım borcu (', @KasimKalan, N' TL) ödendi.');

    SAVE TRANSACTION KasimOdendi;
    PRINT N'  Kayıt noktası oluşturuldu: KasimOdendi';

    INSERT INTO Odemeler (TahakkukID, Tutar, OdemeYontemi) VALUES (@TAralik, -500, N'Nakit');   -- HATA (CHECK)
    PRINT N'  Aralık ödemesi alındı (bu satır çalışmamalı).';
END TRY
BEGIN CATCH
    PRINT CONCAT(N'  HATA yakalandı: ', ERROR_MESSAGE());
    PRINT CONCAT(N'  XACT_STATE() = ', XACT_STATE(), N' (1: işlem hâlâ commit edilebilir)');
    IF XACT_STATE() = 1
    BEGIN
        ROLLBACK TRANSACTION KasimOdendi;
        PRINT N'  Yalnızca kayıt noktasından sonrası geri alındı.';
    END
END CATCH;

IF XACT_STATE() = 1
BEGIN
    COMMIT TRANSACTION TR4;
    PRINT N'TR4 COMMIT edildi: Kasım ödemesi kalıcı hale geldi.';
END
ELSE IF XACT_STATE() = -1
BEGIN
    ROLLBACK TRANSACTION;
    PRINT N'TR4 tamamen geri alındı.';
END

SELECT Donem, Tutar, Odenen, Kalan, Durum FROM vw_TahakkukOzet WHERE OgrenciID = 15 AND Donem IN ('2026-11', '2026-12');
GO
