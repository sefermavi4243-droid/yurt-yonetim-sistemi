USE YurtYonetimDB;
GO

-- SP1 - sp_OgrenciYerlestir
-- Öğrenciyi verilen yatağa, yatak verilmezse cinsiyetine uygun bloktaki
-- ilk boş yatağa yerleştirir. (Yerlestirmeler + Yataklar)
CREATE PROCEDURE sp_OgrenciYerlestir
    @OgrenciID        INT,
    @YatakID          INT  = NULL,
    @BaslangicTarihi  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Cinsiyet CHAR(1), @Durum NVARCHAR(10);

    SELECT @Cinsiyet = Cinsiyet, @Durum = Durum FROM Ogrenciler WHERE OgrenciID = @OgrenciID;

    IF @Cinsiyet IS NULL
        THROW 51001, N'Öğrenci bulunamadı.', 1;
    IF @Durum <> N'Aktif'
        THROW 51002, N'Yurttan ayrılmış öğrenci yerleştirilemez.', 1;
    IF EXISTS (SELECT 1 FROM Yerlestirmeler WHERE OgrenciID = @OgrenciID AND BitisTarihi IS NULL)
        THROW 51003, N'Öğrenci zaten bir yatağa yerleştirilmiş. Oda değişikliği işlemini kullanınız.', 1;

    IF @YatakID IS NULL
    BEGIN
        SELECT TOP (1) @YatakID = y.YatakID
        FROM   Yataklar y
        JOIN   Odalar od ON od.OdaID = y.OdaID
        JOIN   Bloklar b ON b.BlokID = od.BlokID
        WHERE  y.Durum = N'Boş' AND od.Durum = N'Aktif' AND b.Cinsiyet = @Cinsiyet
        ORDER BY b.BlokAdi, od.Kat, od.OdaNo, y.YatakNo;

        IF @YatakID IS NULL
            THROW 51004, N'Öğrencinin cinsiyetine uygun boş yatak bulunmamaktadır.', 1;
    END
    ELSE IF NOT EXISTS (SELECT 1 FROM Yataklar WHERE YatakID = @YatakID AND Durum = N'Boş')
        THROW 51005, N'Seçilen yatak mevcut değil veya boş değil.', 1;

    INSERT INTO Yerlestirmeler (OgrenciID, YatakID, BaslangicTarihi)
    VALUES (@OgrenciID, @YatakID, ISNULL(@BaslangicTarihi, CAST(GETDATE() AS DATE)));

    SELECT YerlestirmeID, OgrenciID, AdSoyad, BlokAdi, OdaNo, YatakNo, OdaTipi, AylikUcret
    FROM   vw_AktifYerlesimler WHERE OgrenciID = @OgrenciID;
END
GO

-- SP2 - sp_OgrenciEkle  (ÇOK TABLOLU + TRANSACTION)
-- Yeni öğrenci kaydı açar; istenirse aynı işlem içinde yerleştirir.
-- Yerleştirme başarısız olursa öğrenci kaydı da geri alınır.
CREATE PROCEDURE sp_OgrenciEkle
    @TCKimlikNo     VARCHAR(20),   -- kolondan geniş: fazla hane kırpılmasın, hata versin
    @Ad             NVARCHAR(50),
    @Soyad          NVARCHAR(50),
    @Cinsiyet       CHAR(1),
    @DogumTarihi    DATE,
    @Telefon        VARCHAR(20),
    @Eposta         NVARCHAR(100),
    @UniversiteID   INT,
    @Bolum          NVARCHAR(100),
    @SinifDuzeyi    TINYINT,
    @VeliAdSoyad    NVARCHAR(100),
    @VeliTelefon    VARCHAR(20),
    @Yerlestir      BIT = 0,
    @YatakID        INT = NULL,
    @YeniOgrenciID  INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM Ogrenciler WHERE TCKimlikNo = @TCKimlikNo)
        THROW 51010, N'Bu T.C. kimlik numarası ile kayıtlı bir öğrenci zaten var.', 1;
    IF EXISTS (SELECT 1 FROM Ogrenciler WHERE Eposta = @Eposta)
        THROW 51011, N'Bu e-posta adresi başka bir öğrenci tarafından kullanılıyor.', 1;
    IF NOT EXISTS (SELECT 1 FROM Universiteler WHERE UniversiteID = @UniversiteID)
        THROW 51012, N'Geçersiz üniversite.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO Ogrenciler (TCKimlikNo, Ad, Soyad, Cinsiyet, DogumTarihi, Telefon, Eposta,
                                UniversiteID, Bolum, SinifDuzeyi, VeliAdSoyad, VeliTelefon)
        VALUES (@TCKimlikNo, LTRIM(RTRIM(@Ad)), UPPER(LTRIM(RTRIM(@Soyad))), @Cinsiyet, @DogumTarihi, @Telefon, LOWER(@Eposta),
                @UniversiteID, @Bolum, @SinifDuzeyi, @VeliAdSoyad, @VeliTelefon);

        SET @YeniOgrenciID = SCOPE_IDENTITY();

        IF @Yerlestir = 1 OR @YatakID IS NOT NULL
            EXEC sp_OgrenciYerlestir @OgrenciID = @YeniOgrenciID, @YatakID = @YatakID;

        COMMIT TRANSACTION;
        SELECT @YeniOgrenciID AS YeniOgrenciID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- SP3 - sp_OgrenciGuncelle : İletişim / okul bilgilerini günceller
CREATE PROCEDURE sp_OgrenciGuncelle
    @OgrenciID    INT,
    @Telefon      VARCHAR(20),
    @Eposta       NVARCHAR(100),
    @Bolum        NVARCHAR(100),
    @SinifDuzeyi  TINYINT,
    @VeliAdSoyad  NVARCHAR(100),
    @VeliTelefon  VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @OgrenciID)
        THROW 51020, N'Öğrenci bulunamadı.', 1;
    IF EXISTS (SELECT 1 FROM Ogrenciler WHERE Eposta = @Eposta AND OgrenciID <> @OgrenciID)
        THROW 51021, N'Bu e-posta adresi başka bir öğrenci tarafından kullanılıyor.', 1;

    UPDATE Ogrenciler
    SET    Telefon = @Telefon, Eposta = LOWER(@Eposta), Bolum = @Bolum, SinifDuzeyi = @SinifDuzeyi,
           VeliAdSoyad = @VeliAdSoyad, VeliTelefon = @VeliTelefon
    WHERE  OgrenciID = @OgrenciID;
END
GO

-- SP4 - sp_OgrenciSil : Hatalı açılmış (geçmişi olmayan) kaydı siler.
-- Geçmişi olan öğrenci için trigger (T12) silmeyi engeller.
CREATE PROCEDURE sp_OgrenciSil
    @OgrenciID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @OgrenciID)
        THROW 51030, N'Öğrenci bulunamadı.', 1;
    DELETE FROM Ogrenciler WHERE OgrenciID = @OgrenciID;
END
GO

-- SP5 - sp_OdaDegistir  (ÇOK TABLOLU + TRANSACTION)
-- Eski yerleştirmeyi kapatır, yeni yerleştirme açar, değişikliği
-- OdaDegisiklikleri tablosuna kaydeder. Yatak durumları trigger ile
-- güncellenir. Herhangi bir adım başarısızsa tümü geri alınır.
CREATE PROCEDURE sp_OdaDegistir
    @OgrenciID    INT,
    @YeniYatakID  INT,
    @Gerekce      NVARCHAR(250),
    @PersonelID   INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @EskiYerlestirmeID INT, @EskiYatakID INT, @Bugun DATE = CAST(GETDATE() AS DATE);

    SELECT @EskiYerlestirmeID = YerlestirmeID, @EskiYatakID = YatakID
    FROM   Yerlestirmeler WHERE OgrenciID = @OgrenciID AND BitisTarihi IS NULL;

    IF @EskiYerlestirmeID IS NULL
        THROW 51040, N'Öğrencinin aktif bir yerleştirmesi yok; önce yerleştirme yapınız.', 1;
    IF @EskiYatakID = @YeniYatakID
        THROW 51041, N'Yeni yatak, mevcut yatak ile aynı olamaz.', 1;
    IF NOT EXISTS (SELECT 1 FROM Yataklar WHERE YatakID = @YeniYatakID AND Durum = N'Boş')
        THROW 51042, N'Seçilen yeni yatak mevcut değil veya boş değil.', 1;
    IF @PersonelID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM Personeller WHERE PersonelID = @PersonelID AND Aktif = 1)
        THROW 51043, N'İşlemi yapan personel geçersiz veya pasif.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1) Eski yerleştirmeyi kapat (trigger eski yatağı 'Boş' yapar)
        UPDATE Yerlestirmeler SET BitisTarihi = @Bugun WHERE YerlestirmeID = @EskiYerlestirmeID;

        -- 2) Yeni yerleştirme (trigger cinsiyet/boşluk kontrolü yapar, yatağı 'Dolu' yapar)
        INSERT INTO Yerlestirmeler (OgrenciID, YatakID, BaslangicTarihi)
        VALUES (@OgrenciID, @YeniYatakID, @Bugun);

        -- 3) Değişiklik geçmişi
        INSERT INTO OdaDegisiklikleri (OgrenciID, EskiYatakID, YeniYatakID, Gerekce, PersonelID)
        VALUES (@OgrenciID, @EskiYatakID, @YeniYatakID, @Gerekce, @PersonelID);

        COMMIT TRANSACTION;

        SELECT OgrenciID, AdSoyad, BlokAdi, OdaNo, YatakNo FROM vw_AktifYerlesimler WHERE OgrenciID = @OgrenciID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- SP6 - sp_AylikTahakkukOlustur  (ÇOK TABLOLU + TRANSACTION)
-- Belirtilen dönem için yurtta kalan her öğrenciye oda tipinin aylık
-- ücreti kadar tahakkuk (borç) oluşturur. Daha önce oluşturulmuş
-- tahakkuklar atlanır. Son ödeme günü ayın 10'udur.
CREATE PROCEDURE sp_AylikTahakkukOlustur
    @Donem CHAR(7)          -- 'YYYY-AA'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @AyBasi DATE, @Adet INT;

    IF @Donem NOT LIKE '20[0-9][0-9]-[01][0-9]' OR SUBSTRING(@Donem, 6, 2) NOT BETWEEN '01' AND '12'
        THROW 51050, N'Dönem YYYY-AA biçiminde olmalıdır (örn. 2026-12).', 1;

    SET @AyBasi = CAST(@Donem + '-01' AS DATE);

    IF @AyBasi > DATEADD(MONTH, 1, CAST(GETDATE() AS DATE))
        THROW 51051, N'En fazla bir sonraki ay için tahakkuk oluşturulabilir.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO Tahakkuklar (OgrenciID, Donem, Tutar, SonOdemeTarihi)
        SELECT v.OgrenciID, @Donem, v.AylikUcret, DATEADD(DAY, 9, @AyBasi)
        FROM   vw_AktifYerlesimler v
        WHERE  v.BaslangicTarihi <= EOMONTH(@AyBasi)
          AND  NOT EXISTS (SELECT 1 FROM Tahakkuklar t WHERE t.OgrenciID = v.OgrenciID AND t.Donem = @Donem);

        SET @Adet = @@ROWCOUNT;

        INSERT INTO IslemLoglari (TabloAdi, IslemTipi, KayitID, Aciklama)
        VALUES (N'Tahakkuklar', 'INSERT', NULL, CONCAT(@Donem, N' dönemi için ', @Adet, N' öğrenciye tahakkuk oluşturuldu.'));

        COMMIT TRANSACTION;
        SELECT @Adet AS OlusturulanTahakkuk;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- SP7 - sp_OdemeYap : Tahakkuka ödeme alır (kısmi ödeme desteklenir)
CREATE PROCEDURE sp_OdemeYap
    @TahakkukID    INT,
    @Tutar         DECIMAL(10,2),
    @OdemeYontemi  NVARCHAR(15) = N'Nakit',
    @OdemeID       INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Kalan DECIMAL(10,2);

    SELECT @Kalan = Kalan FROM vw_TahakkukOzet WHERE TahakkukID = @TahakkukID;

    IF @Kalan IS NULL
        THROW 51060, N'Tahakkuk bulunamadı.', 1;
    IF @Tutar IS NULL OR @Tutar <= 0
        THROW 51061, N'Ödeme tutarı sıfırdan büyük olmalıdır.', 1;
    IF @Kalan = 0
        THROW 51062, N'Bu tahakkukun borcu tamamen ödenmiş.', 1;
    IF @Tutar > @Kalan
    BEGIN
        DECLARE @Msg NVARCHAR(200) = CONCAT(N'Ödeme tutarı kalan borçtan fazla olamaz. Kalan borç: ', @Kalan, N' TL');
        THROW 51063, @Msg, 1;
    END

    INSERT INTO Odemeler (TahakkukID, Tutar, OdemeYontemi) VALUES (@TahakkukID, @Tutar, @OdemeYontemi);
    SET @OdemeID = SCOPE_IDENTITY();

    SELECT o.OdemeID, o.MakbuzNo, o.Tutar, t.Donem, t.Durum AS TahakkukDurumu
    FROM   Odemeler o JOIN Tahakkuklar t ON t.TahakkukID = o.TahakkukID
    WHERE  o.OdemeID = @OdemeID;
END
GO

-- SP8 - sp_OdemeIptal : Hatalı ödemeyi siler (trigger durumu düzeltir)
CREATE PROCEDURE sp_OdemeIptal
    @OdemeID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Odemeler WHERE OdemeID = @OdemeID)
        THROW 51070, N'Ödeme bulunamadı.', 1;
    IF EXISTS (SELECT 1 FROM Odemeler o JOIN Tahakkuklar t ON t.TahakkukID = o.TahakkukID
               JOIN Ogrenciler s ON s.OgrenciID = t.OgrenciID
               WHERE o.OdemeID = @OdemeID AND s.Durum = N'Ayrıldı')
        THROW 51071, N'Yurttan ayrılmış öğrencinin ödemesi iptal edilemez.', 1;

    DELETE FROM Odemeler WHERE OdemeID = @OdemeID;
END
GO

-- SP9 - sp_IzinTalebiOlustur
CREATE PROCEDURE sp_IzinTalebiOlustur
    @OgrenciID        INT,
    @IzinTuru         NVARCHAR(20),
    @BaslangicTarihi  DATE,
    @BitisTarihi      DATE,
    @GidilecekAdres   NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    IF @BitisTarihi < @BaslangicTarihi
        THROW 51080, N'İzin bitiş tarihi başlangıç tarihinden önce olamaz.', 1;
    IF @BaslangicTarihi < CAST(GETDATE() AS DATE)
        THROW 51081, N'Geçmiş tarihli izin talebi oluşturulamaz.', 1;
    IF LEN(ISNULL(@GidilecekAdres, N'')) < 5
        THROW 51082, N'Gidilecek adres en az 5 karakter olmalıdır.', 1;

    INSERT INTO Izinler (OgrenciID, IzinTuru, BaslangicTarihi, BitisTarihi, GidilecekAdres)
    VALUES (@OgrenciID, @IzinTuru, @BaslangicTarihi, @BitisTarihi, @GidilecekAdres);

    SELECT SCOPE_IDENTITY() AS YeniIzinID;
END
GO

-- SP10 - sp_IzinKarar : İzni onaylar veya reddeder
CREATE PROCEDURE sp_IzinKarar
    @IzinID      INT,
    @PersonelID  INT,
    @Onay        BIT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Izinler WHERE IzinID = @IzinID)
        THROW 51090, N'İzin kaydı bulunamadı.', 1;

    UPDATE Izinler
    SET    Durum = CASE WHEN @Onay = 1 THEN N'Onaylandı' ELSE N'Reddedildi' END,
           OnaylayanPersonelID = @PersonelID
    WHERE  IzinID = @IzinID;
END
GO

-- SP11 - sp_GirisCikisKaydet
CREATE PROCEDURE sp_GirisCikisKaydet
    @OgrenciID    INT,
    @HareketTipi  NVARCHAR(5),
    @Kapi         NVARCHAR(20) = N'Ana Kapı'
AS
BEGIN
    SET NOCOUNT ON;
    IF @HareketTipi NOT IN (N'Giriş', N'Çıkış')
        THROW 51100, N'Hareket tipi Giriş veya Çıkış olmalıdır.', 1;

    INSERT INTO GirisCikislar (OgrenciID, HareketTipi, Kapi) VALUES (@OgrenciID, @HareketTipi, @Kapi);

    -- Onaylı izinli öğrencinin yurda girişi bilgi amaçlı bildirilir
    IF @HareketTipi = N'Giriş' AND EXISTS (SELECT 1 FROM Izinler
              WHERE OgrenciID = @OgrenciID AND Durum = N'Onaylandı'
                AND CAST(GETDATE() AS DATE) BETWEEN BaslangicTarihi AND BitisTarihi)
        PRINT N'Bilgi: Öğrenci izin süresi bitmeden yurda giriş yaptı.';
END
GO

-- SP12 - sp_OgrenciAyrilis  (ÇOK TABLOLU + TRANSACTION)
-- Borç kontrolü yapar, ayrılış kaydı oluşturur. Trigger (T18) aynı
-- transaction içinde yerleştirmeyi kapatır, yatağı boşaltır, öğrenci
-- durumunu günceller ve bekleyen izinleri reddeder.
CREATE PROCEDURE sp_OgrenciAyrilis
    @OgrenciID      INT,
    @AyrilisNedeni  NVARCHAR(20),
    @Aciklama       NVARCHAR(250) = NULL,
    @PersonelID     INT = NULL,
    @AyrilisTarihi  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Borc DECIMAL(10,2), @Msg NVARCHAR(250);

    IF NOT EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @OgrenciID)
        THROW 51110, N'Öğrenci bulunamadı.', 1;
    IF EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @OgrenciID AND Durum = N'Ayrıldı')
        THROW 51111, N'Öğrenci zaten yurttan ayrılmış.', 1;

    SELECT @Borc = ISNULL(SUM(Kalan), 0) FROM vw_TahakkukOzet WHERE OgrenciID = @OgrenciID;
    IF @Borc > 0
    BEGIN
        SET @Msg = CONCAT(N'Öğrencinin ', FORMAT(@Borc, 'N2', 'tr-TR'), N' TL ödenmemiş borcu var. Ayrılış yapılamaz.');
        THROW 51112, @Msg, 1;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO Ayrilislar (OgrenciID, AyrilisTarihi, AyrilisNedeni, Aciklama, IslemiYapanPersonelID)
        VALUES (@OgrenciID, ISNULL(@AyrilisTarihi, CAST(GETDATE() AS DATE)), @AyrilisNedeni, @Aciklama, @PersonelID);

        COMMIT TRANSACTION;

        SELECT a.AyrilisID, o.Ad + N' ' + o.Soyad AS AdSoyad, o.Durum, a.AyrilisTarihi, a.AyrilisNedeni
        FROM   Ayrilislar a JOIN Ogrenciler o ON o.OgrenciID = a.OgrenciID
        WHERE  a.OgrenciID = @OgrenciID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- SP13 - sp_OdaEkle : Yeni oda ekler (yataklar trigger ile oluşur)
CREATE PROCEDURE sp_OdaEkle
    @BlokID    INT,
    @OdaNo     NVARCHAR(10),
    @Kat       TINYINT,
    @OdaTipID  INT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM Odalar WHERE BlokID = @BlokID AND OdaNo = @OdaNo)
        THROW 51120, N'Bu blokta aynı numaralı bir oda zaten var.', 1;

    INSERT INTO Odalar (BlokID, OdaNo, Kat, OdaTipID) VALUES (@BlokID, @OdaNo, @Kat, @OdaTipID);
    SELECT SCOPE_IDENTITY() AS YeniOdaID;
END
GO

-- SP14 - sp_OdaDurumDegistir : Odayı bakıma alır / bakımdan çıkarır
CREATE PROCEDURE sp_OdaDurumDegistir
    @OdaID  INT,
    @Durum  NVARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Odalar WHERE OdaID = @OdaID)
        THROW 51130, N'Oda bulunamadı.', 1;
    UPDATE Odalar SET Durum = @Durum WHERE OdaID = @OdaID;
END
GO

-- SP15 - sp_PersonelEkle
CREATE PROCEDURE sp_PersonelEkle
    @TCKimlikNo  VARCHAR(20),
    @Ad          NVARCHAR(50),
    @Soyad       NVARCHAR(50),
    @UnvanID     INT,
    @Telefon     VARCHAR(20),
    @Eposta      NVARCHAR(100),
    @Maas        DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM Personeller WHERE TCKimlikNo = @TCKimlikNo)
        THROW 51140, N'Bu T.C. kimlik numarası ile kayıtlı personel var.', 1;

    INSERT INTO Personeller (TCKimlikNo, Ad, Soyad, UnvanID, Telefon, Eposta, Maas)
    VALUES (@TCKimlikNo, @Ad, UPPER(@Soyad), @UnvanID, @Telefon, LOWER(@Eposta), @Maas);
    SELECT SCOPE_IDENTITY() AS YeniPersonelID;
END
GO

-- SP16 - sp_PersonelPasifeAl : (DELETE -> trigger ile soft delete)
CREATE PROCEDURE sp_PersonelPasifeAl
    @PersonelID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Personeller WHERE PersonelID = @PersonelID AND Aktif = 1)
        THROW 51150, N'Aktif personel bulunamadı.', 1;
    DELETE FROM Personeller WHERE PersonelID = @PersonelID;
END
GO

-- SP17 - sp_GorevAta
CREATE PROCEDURE sp_GorevAta
    @PersonelID   INT,
    @GorevTanimi  NVARCHAR(250),
    @SonTarih     DATE,
    @Oncelik      NVARCHAR(10) = N'Normal',
    @BlokID       INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @SonTarih < CAST(GETDATE() AS DATE)
        THROW 51160, N'Görevin son tarihi bugünden önce olamaz.', 1;

    INSERT INTO PersonelGorevleri (PersonelID, BlokID, GorevTanimi, Oncelik, SonTarih)
    VALUES (@PersonelID, @BlokID, @GorevTanimi, @Oncelik, @SonTarih);
    SELECT SCOPE_IDENTITY() AS YeniGorevID;
END
GO

-- SP18 - sp_GorevDurumGuncelle
CREATE PROCEDURE sp_GorevDurumGuncelle
    @GorevID  INT,
    @Durum    NVARCHAR(15)
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM PersonelGorevleri WHERE GorevID = @GorevID)
        THROW 51170, N'Görev bulunamadı.', 1;
    UPDATE PersonelGorevleri SET Durum = @Durum WHERE GorevID = @GorevID;
END
GO

-- RAPORLAMA PROSEDÜRLERİ

/* SP19 - sp_DolulukRaporu : Blok bazında yatak doluluğu */
CREATE PROCEDURE sp_DolulukRaporu
    @BlokID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT  b.BlokAdi,
            CASE b.Cinsiyet WHEN 'E' THEN N'Erkek' ELSE N'Kız' END   AS Cinsiyet,
            COUNT(DISTINCT od.OdaID)                                  AS OdaSayisi,
            COUNT(y.YatakID)                                          AS ToplamYatak,
            SUM(CASE WHEN y.Durum = N'Dolu'    THEN 1 ELSE 0 END)     AS Dolu,
            SUM(CASE WHEN y.Durum = N'Boş'     THEN 1 ELSE 0 END)     AS Bos,
            SUM(CASE WHEN y.Durum = N'Arızalı' THEN 1 ELSE 0 END)     AS Arizali,
            CAST(100.0 * SUM(CASE WHEN y.Durum = N'Dolu' THEN 1 ELSE 0 END) / NULLIF(COUNT(y.YatakID), 0) AS DECIMAL(5,1)) AS DolulukYuzde
    FROM    Bloklar b
    LEFT JOIN Odalar od  ON od.BlokID = b.BlokID
    LEFT JOIN Yataklar y ON y.OdaID   = od.OdaID
    WHERE   @BlokID IS NULL OR b.BlokID = @BlokID
    GROUP BY b.BlokAdi, b.Cinsiyet
    ORDER BY b.BlokAdi;
END
GO

/* SP20 - sp_BorcluOgrenciler : Belirli tutarın üzerinde borcu olanlar */
CREATE PROCEDURE sp_BorcluOgrenciler
    @MinBorc DECIMAL(10,2) = 0
AS
BEGIN
    SET NOCOUNT ON;
    SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, o.Telefon, o.VeliTelefon,
            COUNT(*)            AS BorcluDonemSayisi,
            SUM(v.Kalan)        AS ToplamBorc,
            MAX(v.GecikmeGun)   AS EnUzunGecikmeGun
    FROM    vw_TahakkukOzet v
    JOIN    Ogrenciler o ON o.OgrenciID = v.OgrenciID
    WHERE   v.Kalan > 0
    GROUP BY o.OgrenciID, o.Ad, o.Soyad, o.Telefon, o.VeliTelefon
    HAVING  SUM(v.Kalan) > @MinBorc
    ORDER BY ToplamBorc DESC;
END
GO

/* SP21 - sp_OgrenciHesapOzeti : Bir öğrencinin dönem dönem hesap dökümü */
CREATE PROCEDURE sp_OgrenciHesapOzeti
    @OgrenciID INT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @OgrenciID)
        THROW 51180, N'Öğrenci bulunamadı.', 1;

    SELECT  v.Donem, v.Tutar, v.Odenen, v.Kalan, v.SonOdemeTarihi, v.Durum, v.GecikmeGun,
            (SELECT COUNT(*) FROM Odemeler p WHERE p.TahakkukID = v.TahakkukID) AS OdemeAdedi
    FROM    vw_TahakkukOzet v
    WHERE   v.OgrenciID = @OgrenciID
    ORDER BY v.Donem;
END
GO

/* SP22 - sp_PersonelGorevRaporu : Personel bazında görev performansı */
CREATE PROCEDURE sp_PersonelGorevRaporu
AS
BEGIN
    SET NOCOUNT ON;
    SELECT  p.PersonelID, p.Ad + N' ' + p.Soyad AS Personel, u.UnvanAdi,
            COUNT(g.GorevID)                                                            AS ToplamGorev,
            SUM(CASE WHEN g.Durum = N'Tamamlandı' THEN 1 ELSE 0 END)                     AS Tamamlanan,
            SUM(CASE WHEN g.Durum IN (N'Atandı', N'Devam Ediyor') THEN 1 ELSE 0 END)     AS Acik,
            SUM(CASE WHEN g.Durum IN (N'Atandı', N'Devam Ediyor')
                      AND g.SonTarih < CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END)        AS Geciken
    FROM    Personeller p
    JOIN    Unvanlar u ON u.UnvanID = p.UnvanID
    LEFT JOIN PersonelGorevleri g ON g.PersonelID = p.PersonelID
    WHERE   p.Aktif = 1
    GROUP BY p.PersonelID, p.Ad, p.Soyad, u.UnvanAdi
    ORDER BY ToplamGorev DESC, Personel;
END
GO

/* SP23 - sp_DonemTahsilatRaporu : Dönem bazında tahakkuk / tahsilat */
CREATE PROCEDURE sp_DonemTahsilatRaporu
AS
BEGIN
    SET NOCOUNT ON;
    SELECT  v.Donem,
            COUNT(*)            AS TahakkukSayisi,
            SUM(v.Tutar)        AS ToplamTahakkuk,
            SUM(v.Odenen)       AS ToplamTahsilat,
            SUM(v.Kalan)        AS ToplamAlacak,
            CAST(100.0 * SUM(v.Odenen) / NULLIF(SUM(v.Tutar), 0) AS DECIMAL(5,1)) AS TahsilatYuzde
    FROM    vw_TahakkukOzet v
    GROUP BY v.Donem
    ORDER BY v.Donem;
END
GO

-- GİRİŞ (YÖNETİCİ / ÖĞRENCİ)

/* SP24 - sp_YoneticiEkle : Yönetici hesabı açar, şifreyi tuzlayıp özetler */
CREATE PROCEDURE sp_YoneticiEkle
    @KullaniciAdi  NVARCHAR(30),
    @AdSoyad       NVARCHAR(100),
    @Sifre         NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    IF LEN(ISNULL(@Sifre, N'')) < 6
        THROW 51200, N'Şifre en az 6 karakter olmalıdır.', 1;
    IF EXISTS (SELECT 1 FROM Yoneticiler WHERE KullaniciAdi = @KullaniciAdi)
        THROW 51201, N'Bu kullanıcı adı zaten kullanılıyor.', 1;

    DECLARE @Tuz UNIQUEIDENTIFIER = NEWID();
    INSERT INTO Yoneticiler (KullaniciAdi, AdSoyad, Tuz, SifreOzeti)
    VALUES (@KullaniciAdi, @AdSoyad, @Tuz, HASHBYTES('SHA2_256', CONCAT(CAST(@Tuz AS NVARCHAR(36)), @Sifre)));
END
GO

/* SP25 - sp_YoneticiGiris : Kullanıcı adı ve şifreyi doğrular */
CREATE PROCEDURE sp_YoneticiGiris
    @KullaniciAdi  NVARCHAR(30),
    @Sifre         NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ID INT;

    SELECT @ID = YoneticiID
    FROM   Yoneticiler
    WHERE  KullaniciAdi = @KullaniciAdi AND Aktif = 1
      AND  SifreOzeti = HASHBYTES('SHA2_256', CONCAT(CAST(Tuz AS NVARCHAR(36)), @Sifre));

    IF @ID IS NULL
        THROW 51205, N'Kullanıcı adı veya şifre hatalı.', 1;

    UPDATE Yoneticiler SET SonGiris = SYSDATETIME() WHERE YoneticiID = @ID;
    SELECT YoneticiID, KullaniciAdi, AdSoyad FROM Yoneticiler WHERE YoneticiID = @ID;
END
GO

/* SP26 - sp_OgrenciGiris : Öğrenciyi T.C. kimlik no ve doğum tarihi ile doğrular */
CREATE PROCEDURE sp_OgrenciGiris
    @TCKimlikNo   VARCHAR(20),
    @DogumTarihi  DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ID INT, @Durum NVARCHAR(10);

    SELECT @ID = OgrenciID, @Durum = Durum
    FROM   Ogrenciler
    WHERE  TCKimlikNo = @TCKimlikNo AND DogumTarihi = @DogumTarihi;

    IF @ID IS NULL
        THROW 51210, N'T.C. kimlik numarası veya doğum tarihi hatalı.', 1;
    IF @Durum <> N'Aktif'
        THROW 51211, N'Yurttan ayrılmış öğrenci sisteme giriş yapamaz.', 1;

    SELECT OgrenciID, Ad + N' ' + Soyad AS AdSoyad FROM Ogrenciler WHERE OgrenciID = @ID;
END
GO

PRINT N'03 - Stored procedure''ler oluşturuldu.';
GO
