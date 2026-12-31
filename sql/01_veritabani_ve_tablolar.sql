-- Not: Veritabanı varsa silinip yeniden oluşturulur.
USE master;
GO

IF DB_ID(N'YurtYonetimDB') IS NOT NULL
BEGIN
    ALTER DATABASE YurtYonetimDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE YurtYonetimDB;
END
GO

CREATE DATABASE YurtYonetimDB COLLATE Turkish_CI_AS;
GO

USE YurtYonetimDB;
GO

-- 1) UNIVERSITELER : Öğrencilerin okuduğu üniversiteler
CREATE TABLE Universiteler (
    UniversiteID   INT IDENTITY(1,1) NOT NULL,
    UniversiteAdi  NVARCHAR(150)     NOT NULL,
    Sehir          NVARCHAR(50)      NOT NULL,
    CONSTRAINT PK_Universiteler     PRIMARY KEY (UniversiteID),
    CONSTRAINT UQ_Universiteler_Adi UNIQUE (UniversiteAdi)
);
GO

-- 2) BLOKLAR : Yurt blokları (her blok tek cinsiyete hizmet verir)
CREATE TABLE Bloklar (
    BlokID     INT IDENTITY(1,1) NOT NULL,
    BlokAdi    NVARCHAR(20)      NOT NULL,
    Cinsiyet   CHAR(1)           NOT NULL,
    KatSayisi  TINYINT           NOT NULL,
    CONSTRAINT PK_Bloklar           PRIMARY KEY (BlokID),
    CONSTRAINT UQ_Bloklar_BlokAdi   UNIQUE (BlokAdi),
    CONSTRAINT CK_Bloklar_Cinsiyet  CHECK (Cinsiyet IN ('E','K')),
    CONSTRAINT CK_Bloklar_KatSayisi CHECK (KatSayisi BETWEEN 1 AND 20)
);
GO

-- 3) ODATIPLERI : Oda tipi -> kapasite ve aylık ücret
-- (Ücret oda tipine bağlıdır; odada tekrar edilmez -> 3NF)
CREATE TABLE OdaTipleri (
    OdaTipID    INT IDENTITY(1,1) NOT NULL,
    TipAdi      NVARCHAR(30)      NOT NULL,
    Kapasite    TINYINT           NOT NULL,
    AylikUcret  DECIMAL(10,2)     NOT NULL,
    Aciklama    NVARCHAR(200)     NULL,
    CONSTRAINT PK_OdaTipleri          PRIMARY KEY (OdaTipID),
    CONSTRAINT UQ_OdaTipleri_TipAdi   UNIQUE (TipAdi),
    CONSTRAINT CK_OdaTipleri_Kapasite CHECK (Kapasite BETWEEN 1 AND 6),
    CONSTRAINT CK_OdaTipleri_Ucret    CHECK (AylikUcret > 0)
);
GO

-- 4) ODALAR
CREATE TABLE Odalar (
    OdaID     INT IDENTITY(1,1) NOT NULL,
    BlokID    INT               NOT NULL,
    OdaNo     NVARCHAR(10)      NOT NULL,
    Kat       TINYINT           NOT NULL,
    OdaTipID  INT               NOT NULL,
    Durum     NVARCHAR(10)      NOT NULL CONSTRAINT DF_Odalar_Durum DEFAULT (N'Aktif'),
    CONSTRAINT PK_Odalar             PRIMARY KEY (OdaID),
    CONSTRAINT FK_Odalar_Bloklar     FOREIGN KEY (BlokID)   REFERENCES Bloklar(BlokID),
    CONSTRAINT FK_Odalar_OdaTipleri  FOREIGN KEY (OdaTipID) REFERENCES OdaTipleri(OdaTipID),
    CONSTRAINT UQ_Odalar_BlokOda     UNIQUE (BlokID, OdaNo),
    CONSTRAINT CK_Odalar_Durum       CHECK (Durum IN (N'Aktif', N'Bakımda')),
    CONSTRAINT CK_Odalar_Kat         CHECK (Kat <= 20)
);
GO

-- 5) YATAKLAR : Oda eklendiğinde trigger ile otomatik oluşturulur
CREATE TABLE Yataklar (
    YatakID  INT IDENTITY(1,1) NOT NULL,
    OdaID    INT               NOT NULL,
    YatakNo  CHAR(1)           NOT NULL,
    Durum    NVARCHAR(10)      NOT NULL CONSTRAINT DF_Yataklar_Durum DEFAULT (N'Boş'),
    CONSTRAINT PK_Yataklar          PRIMARY KEY (YatakID),
    CONSTRAINT FK_Yataklar_Odalar   FOREIGN KEY (OdaID) REFERENCES Odalar(OdaID) ON DELETE CASCADE,
    CONSTRAINT UQ_Yataklar_OdaYatak UNIQUE (OdaID, YatakNo),
    CONSTRAINT CK_Yataklar_YatakNo  CHECK (YatakNo LIKE '[A-F]'),
    CONSTRAINT CK_Yataklar_Durum    CHECK (Durum IN (N'Boş', N'Dolu', N'Arızalı'))
);
GO

-- 6) OGRENCILER
CREATE TABLE Ogrenciler (
    OgrenciID     INT IDENTITY(1,1) NOT NULL,
    TCKimlikNo    CHAR(11)          NOT NULL,
    Ad            NVARCHAR(50)      NOT NULL,
    Soyad         NVARCHAR(50)      NOT NULL,
    Cinsiyet      CHAR(1)           NOT NULL,
    DogumTarihi   DATE              NOT NULL,
    Telefon       VARCHAR(11)       NOT NULL,
    Eposta        NVARCHAR(100)     NOT NULL,
    UniversiteID  INT               NOT NULL,
    Bolum         NVARCHAR(100)     NOT NULL,
    SinifDuzeyi   TINYINT           NOT NULL CONSTRAINT DF_Ogrenciler_Sinif DEFAULT (1),
    VeliAdSoyad   NVARCHAR(100)     NOT NULL,
    VeliTelefon   VARCHAR(11)       NOT NULL,
    KayitTarihi   DATE              NOT NULL CONSTRAINT DF_Ogrenciler_KayitTarihi DEFAULT (CAST(GETDATE() AS DATE)),
    Durum         NVARCHAR(10)      NOT NULL CONSTRAINT DF_Ogrenciler_Durum DEFAULT (N'Aktif'),
    CONSTRAINT PK_Ogrenciler               PRIMARY KEY (OgrenciID),
    CONSTRAINT FK_Ogrenciler_Universiteler FOREIGN KEY (UniversiteID) REFERENCES Universiteler(UniversiteID),
    CONSTRAINT UQ_Ogrenciler_TCKimlikNo    UNIQUE (TCKimlikNo),
    CONSTRAINT UQ_Ogrenciler_Eposta        UNIQUE (Eposta),
    CONSTRAINT CK_Ogrenciler_TC            CHECK (TCKimlikNo NOT LIKE '%[^0-9]%' AND LEFT(TCKimlikNo,1) <> '0'),
    CONSTRAINT CK_Ogrenciler_AdSoyad       CHECK (Ad NOT LIKE N'%[0-9]%' AND Soyad NOT LIKE N'%[0-9]%'),
    CONSTRAINT CK_Ogrenciler_VeliAdSoyad   CHECK (VeliAdSoyad NOT LIKE N'%[0-9]%'),
    CONSTRAINT CK_Ogrenciler_Cinsiyet      CHECK (Cinsiyet IN ('E','K')),
    CONSTRAINT CK_Ogrenciler_Yas           CHECK (DogumTarihi <= DATEADD(YEAR, -16, CAST(GETDATE() AS DATE))
                                               AND DogumTarihi >= DATEADD(YEAR, -40, KayitTarihi)),
    CONSTRAINT CK_Ogrenciler_Telefon       CHECK (Telefon LIKE '05[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_Ogrenciler_VeliTelefon   CHECK (VeliTelefon LIKE '05[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_Ogrenciler_Eposta        CHECK (Eposta LIKE N'%_@_%._%'),
    CONSTRAINT CK_Ogrenciler_Sinif         CHECK (SinifDuzeyi BETWEEN 0 AND 6),
    CONSTRAINT CK_Ogrenciler_Durum         CHECK (Durum IN (N'Aktif', N'Ayrıldı'))
);
GO

-- 7) YERLESTIRMELER : Öğrenci-yatak eşleşmesi (geçmiş dahil)
-- BitisTarihi NULL ise yerleştirme aktiftir.
CREATE TABLE Yerlestirmeler (
    YerlestirmeID    INT IDENTITY(1,1) NOT NULL,
    OgrenciID        INT               NOT NULL,
    YatakID          INT               NOT NULL,
    BaslangicTarihi  DATE              NOT NULL CONSTRAINT DF_Yerlestirmeler_Baslangic DEFAULT (CAST(GETDATE() AS DATE)),
    BitisTarihi      DATE              NULL,
    CONSTRAINT PK_Yerlestirmeler            PRIMARY KEY (YerlestirmeID),
    CONSTRAINT FK_Yerlestirmeler_Ogrenciler FOREIGN KEY (OgrenciID) REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT FK_Yerlestirmeler_Yataklar   FOREIGN KEY (YatakID)   REFERENCES Yataklar(YatakID),
    CONSTRAINT CK_Yerlestirmeler_Tarih      CHECK (BitisTarihi IS NULL OR BitisTarihi >= BaslangicTarihi)
);
GO
-- Bir öğrencinin aynı anda yalnızca bir aktif yerleştirmesi olabilir
CREATE UNIQUE INDEX UX_Yerlestirmeler_AktifOgrenci ON Yerlestirmeler(OgrenciID) WHERE BitisTarihi IS NULL;
-- Bir yatakta aynı anda yalnızca bir öğrenci kalabilir
CREATE UNIQUE INDEX UX_Yerlestirmeler_AktifYatak   ON Yerlestirmeler(YatakID)   WHERE BitisTarihi IS NULL;
GO

-- 8) UNVANLAR : Personel unvanları (Müdür, Güvenlik, Temizlik ...)
CREATE TABLE Unvanlar (
    UnvanID   INT IDENTITY(1,1) NOT NULL,
    UnvanAdi  NVARCHAR(50)      NOT NULL,
    CONSTRAINT PK_Unvanlar     PRIMARY KEY (UnvanID),
    CONSTRAINT UQ_Unvanlar_Adi UNIQUE (UnvanAdi)
);
GO

-- 9) PERSONELLER
CREATE TABLE Personeller (
    PersonelID      INT IDENTITY(1,1) NOT NULL,
    TCKimlikNo      CHAR(11)          NOT NULL,
    Ad              NVARCHAR(50)      NOT NULL,
    Soyad           NVARCHAR(50)      NOT NULL,
    UnvanID         INT               NOT NULL,
    Telefon         VARCHAR(11)       NOT NULL,
    Eposta          NVARCHAR(100)     NOT NULL,
    IseGirisTarihi  DATE              NOT NULL CONSTRAINT DF_Personeller_IseGiris DEFAULT (CAST(GETDATE() AS DATE)),
    Maas            DECIMAL(10,2)     NOT NULL,
    Aktif           BIT               NOT NULL CONSTRAINT DF_Personeller_Aktif DEFAULT (1),
    CONSTRAINT PK_Personeller          PRIMARY KEY (PersonelID),
    CONSTRAINT FK_Personeller_Unvanlar FOREIGN KEY (UnvanID) REFERENCES Unvanlar(UnvanID),
    CONSTRAINT UQ_Personeller_TC       UNIQUE (TCKimlikNo),
    CONSTRAINT UQ_Personeller_Eposta   UNIQUE (Eposta),
    CONSTRAINT CK_Personeller_TC       CHECK (TCKimlikNo NOT LIKE '%[^0-9]%' AND LEFT(TCKimlikNo,1) <> '0'),
    CONSTRAINT CK_Personeller_AdSoyad  CHECK (Ad NOT LIKE N'%[0-9]%' AND Soyad NOT LIKE N'%[0-9]%'),
    CONSTRAINT CK_Personeller_Telefon  CHECK (Telefon LIKE '05[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_Personeller_Eposta   CHECK (Eposta LIKE N'%_@_%._%'),
    CONSTRAINT CK_Personeller_Maas     CHECK (Maas > 0)
);
GO

-- 10) ODADEGISIKLIKLERI : Oda değişikliği geçmişi
CREATE TABLE OdaDegisiklikleri (
    DegisiklikID      INT IDENTITY(1,1) NOT NULL,
    OgrenciID         INT               NOT NULL,
    EskiYatakID       INT               NOT NULL,
    YeniYatakID       INT               NOT NULL,
    DegisiklikTarihi  DATETIME2(0)      NOT NULL CONSTRAINT DF_OdaDegisiklikleri_Tarih DEFAULT (SYSDATETIME()),
    Gerekce           NVARCHAR(250)     NOT NULL,
    PersonelID        INT               NULL,
    CONSTRAINT PK_OdaDegisiklikleri             PRIMARY KEY (DegisiklikID),
    CONSTRAINT FK_OdaDegisiklikleri_Ogrenciler  FOREIGN KEY (OgrenciID)   REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT FK_OdaDegisiklikleri_EskiYatak   FOREIGN KEY (EskiYatakID) REFERENCES Yataklar(YatakID),
    CONSTRAINT FK_OdaDegisiklikleri_YeniYatak   FOREIGN KEY (YeniYatakID) REFERENCES Yataklar(YatakID),
    CONSTRAINT FK_OdaDegisiklikleri_Personeller FOREIGN KEY (PersonelID)  REFERENCES Personeller(PersonelID),
    CONSTRAINT CK_OdaDegisiklikleri_Farkli      CHECK (EskiYatakID <> YeniYatakID),
    CONSTRAINT CK_OdaDegisiklikleri_Gerekce     CHECK (LEN(Gerekce) >= 5)
);
GO

-- 11) TAHAKKUKLAR : Öğrenciye aylık yurt ücreti borçlandırması
-- Durum alanı Odemeler tablosundaki trigger ile güncellenir.
CREATE TABLE Tahakkuklar (
    TahakkukID      INT IDENTITY(1,1) NOT NULL,
    OgrenciID       INT               NOT NULL,
    Donem           CHAR(7)           NOT NULL,           -- 'YYYY-AA'
    Tutar           DECIMAL(10,2)     NOT NULL,
    SonOdemeTarihi  DATE              NOT NULL,
    Durum           NVARCHAR(15)      NOT NULL CONSTRAINT DF_Tahakkuklar_Durum DEFAULT (N'Ödenmedi'),
    CONSTRAINT PK_Tahakkuklar            PRIMARY KEY (TahakkukID),
    CONSTRAINT FK_Tahakkuklar_Ogrenciler FOREIGN KEY (OgrenciID) REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT UQ_Tahakkuklar_OgrDonem   UNIQUE (OgrenciID, Donem),
    CONSTRAINT CK_Tahakkuklar_Donem      CHECK (Donem LIKE '20[0-9][0-9]-[01][0-9]' AND SUBSTRING(Donem,6,2) BETWEEN '01' AND '12'),
    CONSTRAINT CK_Tahakkuklar_Tutar      CHECK (Tutar > 0),
    CONSTRAINT CK_Tahakkuklar_Durum      CHECK (Durum IN (N'Ödenmedi', N'Kısmi Ödendi', N'Ödendi'))
);
GO

-- 12) ODEMELER : Bir tahakkuka birden fazla (kısmi) ödeme yapılabilir
CREATE TABLE Odemeler (
    OdemeID       INT IDENTITY(1,1) NOT NULL,
    TahakkukID    INT               NOT NULL,
    Tutar         DECIMAL(10,2)     NOT NULL,
    OdemeTarihi   DATETIME2(0)      NOT NULL CONSTRAINT DF_Odemeler_Tarih DEFAULT (SYSDATETIME()),
    OdemeYontemi  NVARCHAR(15)      NOT NULL CONSTRAINT DF_Odemeler_Yontem DEFAULT (N'Nakit'),
    MakbuzNo      AS ('MKB-' + RIGHT('000000' + CAST(OdemeID AS VARCHAR(10)), 6)) PERSISTED,
    CONSTRAINT PK_Odemeler             PRIMARY KEY (OdemeID),
    CONSTRAINT FK_Odemeler_Tahakkuklar FOREIGN KEY (TahakkukID) REFERENCES Tahakkuklar(TahakkukID),
    CONSTRAINT CK_Odemeler_Tutar       CHECK (Tutar > 0),
    CONSTRAINT CK_Odemeler_Yontem      CHECK (OdemeYontemi IN (N'Nakit', N'Kredi Kartı', N'Havale/EFT'))
);
GO

-- 13) IZINLER : Öğrenci izin talepleri
CREATE TABLE Izinler (
    IzinID               INT IDENTITY(1,1) NOT NULL,
    OgrenciID            INT               NOT NULL,
    IzinTuru             NVARCHAR(20)      NOT NULL,
    BaslangicTarihi      DATE              NOT NULL,
    BitisTarihi          DATE              NOT NULL,
    GidilecekAdres       NVARCHAR(200)     NOT NULL,
    TalepTarihi          DATETIME2(0)      NOT NULL CONSTRAINT DF_Izinler_TalepTarihi DEFAULT (SYSDATETIME()),
    Durum                NVARCHAR(12)      NOT NULL CONSTRAINT DF_Izinler_Durum DEFAULT (N'Beklemede'),
    OnaylayanPersonelID  INT               NULL,
    CONSTRAINT PK_Izinler             PRIMARY KEY (IzinID),
    CONSTRAINT FK_Izinler_Ogrenciler  FOREIGN KEY (OgrenciID)           REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT FK_Izinler_Personeller FOREIGN KEY (OnaylayanPersonelID) REFERENCES Personeller(PersonelID),
    CONSTRAINT CK_Izinler_Tur         CHECK (IzinTuru IN (N'Hafta Sonu', N'Resmi Tatil', N'Sağlık', N'Ailevi', N'Diğer')),
    CONSTRAINT CK_Izinler_Tarih       CHECK (BitisTarihi >= BaslangicTarihi AND DATEDIFF(DAY, BaslangicTarihi, BitisTarihi) <= 30),
    CONSTRAINT CK_Izinler_Durum       CHECK (Durum IN (N'Beklemede', N'Onaylandı', N'Reddedildi'))
);
GO

-- 14) GIRISCIKISLAR : Turnike / kapı giriş-çıkış hareketleri
CREATE TABLE GirisCikislar (
    HareketID      INT IDENTITY(1,1) NOT NULL,
    OgrenciID      INT               NOT NULL,
    HareketTipi    NVARCHAR(5)       NOT NULL,
    HareketZamani  DATETIME2(0)      NOT NULL CONSTRAINT DF_GirisCikislar_Zaman DEFAULT (SYSDATETIME()),
    Kapi           NVARCHAR(20)      NOT NULL CONSTRAINT DF_GirisCikislar_Kapi DEFAULT (N'Ana Kapı'),
    CONSTRAINT PK_GirisCikislar            PRIMARY KEY (HareketID),
    CONSTRAINT FK_GirisCikislar_Ogrenciler FOREIGN KEY (OgrenciID) REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT CK_GirisCikislar_Tip        CHECK (HareketTipi IN (N'Giriş', N'Çıkış')),
    CONSTRAINT CK_GirisCikislar_Kapi       CHECK (Kapi IN (N'Ana Kapı', N'Arka Kapı', N'Otopark Kapısı'))
);
GO
CREATE INDEX IX_GirisCikislar_OgrZaman ON GirisCikislar(OgrenciID, HareketZamani);
GO

-- 15) PERSONELGOREVLERI : Personele atanan işler
CREATE TABLE PersonelGorevleri (
    GorevID            INT IDENTITY(1,1) NOT NULL,
    PersonelID         INT               NOT NULL,
    BlokID             INT               NULL,
    GorevTanimi        NVARCHAR(250)     NOT NULL,
    Oncelik            NVARCHAR(10)      NOT NULL CONSTRAINT DF_PersonelGorevleri_Oncelik DEFAULT (N'Normal'),
    AtamaTarihi        DATE              NOT NULL CONSTRAINT DF_PersonelGorevleri_Atama DEFAULT (CAST(GETDATE() AS DATE)),
    SonTarih           DATE              NOT NULL,
    TamamlanmaTarihi   DATE              NULL,
    Durum              NVARCHAR(15)      NOT NULL CONSTRAINT DF_PersonelGorevleri_Durum DEFAULT (N'Atandı'),
    CONSTRAINT PK_PersonelGorevleri             PRIMARY KEY (GorevID),
    CONSTRAINT FK_PersonelGorevleri_Personeller FOREIGN KEY (PersonelID) REFERENCES Personeller(PersonelID),
    CONSTRAINT FK_PersonelGorevleri_Bloklar     FOREIGN KEY (BlokID)     REFERENCES Bloklar(BlokID),
    CONSTRAINT CK_PersonelGorevleri_Oncelik     CHECK (Oncelik IN (N'Düşük', N'Normal', N'Yüksek', N'Acil')),
    CONSTRAINT CK_PersonelGorevleri_Durum       CHECK (Durum IN (N'Atandı', N'Devam Ediyor', N'Tamamlandı', N'İptal')),
    CONSTRAINT CK_PersonelGorevleri_Tarih       CHECK (SonTarih >= AtamaTarihi),
    CONSTRAINT CK_PersonelGorevleri_Tamamlanma  CHECK (TamamlanmaTarihi IS NULL OR TamamlanmaTarihi >= AtamaTarihi)
);
GO

-- 16) AYRILISLAR : Yurttan ayrılma kayıtları (öğrenci başına bir kez)
CREATE TABLE Ayrilislar (
    AyrilisID              INT IDENTITY(1,1) NOT NULL,
    OgrenciID              INT               NOT NULL,
    AyrilisTarihi          DATE              NOT NULL CONSTRAINT DF_Ayrilislar_Tarih DEFAULT (CAST(GETDATE() AS DATE)),
    AyrilisNedeni          NVARCHAR(20)      NOT NULL,
    Aciklama               NVARCHAR(250)     NULL,
    IslemiYapanPersonelID  INT               NULL,
    CONSTRAINT PK_Ayrilislar             PRIMARY KEY (AyrilisID),
    CONSTRAINT FK_Ayrilislar_Ogrenciler  FOREIGN KEY (OgrenciID)             REFERENCES Ogrenciler(OgrenciID),
    CONSTRAINT FK_Ayrilislar_Personeller FOREIGN KEY (IslemiYapanPersonelID) REFERENCES Personeller(PersonelID),
    CONSTRAINT UQ_Ayrilislar_Ogrenci     UNIQUE (OgrenciID),
    CONSTRAINT CK_Ayrilislar_Neden       CHECK (AyrilisNedeni IN (N'Mezuniyet', N'Kendi İsteği', N'Disiplin', N'Nakil', N'Diğer'))
);
GO

-- 17) ISLEMLOGLARI : Trigger'lar tarafından doldurulan işlem geçmişi
CREATE TABLE IslemLoglari (
    LogID        BIGINT IDENTITY(1,1) NOT NULL,
    TabloAdi     NVARCHAR(50)  NOT NULL,
    IslemTipi    VARCHAR(6)    NOT NULL,
    KayitID      INT           NULL,
    Aciklama     NVARCHAR(500) NOT NULL,
    Kullanici    NVARCHAR(128) NOT NULL CONSTRAINT DF_IslemLoglari_Kullanici DEFAULT (SUSER_SNAME()),
    IslemZamani  DATETIME2(0)  NOT NULL CONSTRAINT DF_IslemLoglari_Zaman DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_IslemLoglari     PRIMARY KEY (LogID),
    CONSTRAINT CK_IslemLoglari_Tip CHECK (IslemTipi IN ('INSERT', 'UPDATE', 'DELETE'))
);
GO

-- 18) YONETICILER : Arayüze yönetici olarak giriş yapan kullanıcılar
-- Şifre açık yazılmaz; rastgele tuz + şifrenin SHA2_256 özeti saklanır.
CREATE TABLE Yoneticiler (
    YoneticiID    INT IDENTITY(1,1) NOT NULL,
    KullaniciAdi  NVARCHAR(30)      NOT NULL,
    AdSoyad       NVARCHAR(100)     NOT NULL,
    Tuz           UNIQUEIDENTIFIER  NOT NULL CONSTRAINT DF_Yoneticiler_Tuz DEFAULT (NEWID()),
    SifreOzeti    VARBINARY(32)     NOT NULL,
    Aktif         BIT               NOT NULL CONSTRAINT DF_Yoneticiler_Aktif DEFAULT (1),
    SonGiris      DATETIME2(0)      NULL,
    CONSTRAINT PK_Yoneticiler           PRIMARY KEY (YoneticiID),
    CONSTRAINT UQ_Yoneticiler_Kullanici UNIQUE (KullaniciAdi),
    CONSTRAINT CK_Yoneticiler_Kullanici CHECK (LEN(KullaniciAdi) >= 3)
);
GO

-- GÖRÜNÜMLER (VIEW) : Arayüz ve raporlarda tekrar kullanılan birleşimler

-- Aktif yerleşimler: hangi öğrenci hangi blok/oda/yatakta
CREATE VIEW vw_AktifYerlesimler AS
SELECT  o.OgrenciID, o.TCKimlikNo, o.Ad + N' ' + o.Soyad AS AdSoyad, o.Cinsiyet,
        u.UniversiteAdi, o.Bolum,
        b.BlokID, b.BlokAdi, od.OdaID, od.OdaNo, od.Kat, y.YatakID, y.YatakNo,
        t.TipAdi AS OdaTipi, t.AylikUcret, yr.YerlestirmeID, yr.BaslangicTarihi
FROM    Yerlestirmeler yr
JOIN    Ogrenciler    o  ON o.OgrenciID    = yr.OgrenciID
JOIN    Universiteler u  ON u.UniversiteID = o.UniversiteID
JOIN    Yataklar      y  ON y.YatakID      = yr.YatakID
JOIN    Odalar        od ON od.OdaID       = y.OdaID
JOIN    Bloklar       b  ON b.BlokID       = od.BlokID
JOIN    OdaTipleri    t  ON t.OdaTipID     = od.OdaTipID
WHERE   yr.BitisTarihi IS NULL;
GO

-- Yatak bazında doluluk durumu
CREATE VIEW vw_YatakDurum AS
SELECT  b.BlokAdi, b.Cinsiyet, od.OdaID, od.OdaNo, od.Kat, t.TipAdi AS OdaTipi, t.AylikUcret,
        od.Durum AS OdaDurum, y.YatakID, y.YatakNo, y.Durum AS YatakDurum,
        o.OgrenciID, o.Ad + N' ' + o.Soyad AS OgrenciAdSoyad
FROM    Yataklar y
JOIN    Odalar     od ON od.OdaID   = y.OdaID
JOIN    Bloklar    b  ON b.BlokID   = od.BlokID
JOIN    OdaTipleri t  ON t.OdaTipID = od.OdaTipID
LEFT JOIN Yerlestirmeler yr ON yr.YatakID = y.YatakID AND yr.BitisTarihi IS NULL
LEFT JOIN Ogrenciler     o  ON o.OgrenciID = yr.OgrenciID;
GO

-- Tahakkuk özeti: ödenen ve kalan tutar
CREATE VIEW vw_TahakkukOzet AS
SELECT  t.TahakkukID, t.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, t.Donem, t.Tutar,
        ISNULL(p.Odenen, 0)             AS Odenen,
        t.Tutar - ISNULL(p.Odenen, 0)   AS Kalan,
        t.SonOdemeTarihi, t.Durum,
        CASE WHEN t.Durum <> N'Ödendi' AND t.SonOdemeTarihi < CAST(GETDATE() AS DATE)
             THEN DATEDIFF(DAY, t.SonOdemeTarihi, CAST(GETDATE() AS DATE)) ELSE 0 END AS GecikmeGun
FROM    Tahakkuklar t
JOIN    Ogrenciler o ON o.OgrenciID = t.OgrenciID
LEFT JOIN (SELECT TahakkukID, SUM(Tutar) AS Odenen FROM Odemeler GROUP BY TahakkukID) p
       ON p.TahakkukID = t.TahakkukID;
GO

-- Her öğrencinin son giriş/çıkış hareketi (içeride mi dışarıda mı)
CREATE VIEW vw_OgrenciSonHareket AS
SELECT  o.OgrenciID, o.Ad + N' ' + o.Soyad AS AdSoyad, s.HareketTipi, s.HareketZamani, s.Kapi,
        CASE WHEN s.HareketTipi = N'Çıkış' THEN N'Dışarıda'
             WHEN s.HareketTipi = N'Giriş' THEN N'İçeride'
             ELSE N'Kayıt Yok' END AS Konum
FROM    Ogrenciler o
OUTER APPLY (SELECT TOP (1) g.HareketTipi, g.HareketZamani, g.Kapi
             FROM GirisCikislar g
             WHERE g.OgrenciID = o.OgrenciID
             ORDER BY g.HareketZamani DESC, g.HareketID DESC) s
WHERE   o.Durum = N'Aktif';
GO

PRINT N'01 - Veritabanı, tablolar ve görünümler oluşturuldu.';
GO
