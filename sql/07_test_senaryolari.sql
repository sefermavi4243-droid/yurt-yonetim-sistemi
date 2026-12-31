-- B-xx: başarılı olması beklenen işlemler, H-xx: engellenmesi beklenen hatalı işlemler
USE YurtYonetimDB;
GO
SET NOCOUNT ON;
IF OBJECT_ID('tempdb..#TestSonuclari') IS NOT NULL DROP TABLE #TestSonuclari;
CREATE TABLE #TestSonuclari (
    No            VARCHAR(5),
    Test          NVARCHAR(150),
    BeklenenHata  INT NULL,
    AlinanHata    INT NULL,
    Sonuc         NVARCHAR(10),
    Mesaj         NVARCHAR(400)
);
GO

-- BÖLÜM 1 - BAŞARILI İŞLEM TESTLERİ

/* B-01: Yeni öğrenci kaydı + otomatik yerleştirme (sp_OgrenciEkle, çok tablolu) */
PRINT N'--- B-01 Yeni öğrenci kaydı ve otomatik yerleştirme';
BEGIN TRY
    DECLARE @Yeni INT;
    EXEC sp_OgrenciEkle '30234567801', N'Nazlı', N'Yurdakul', 'K', '2007-02-14', '05303000001', N'nazli.yurdakul@ogr.local',
                        1, N'Mimarlık', 1, N'Erkan Yurdakul', '05403000001', @Yerlestir = 1, @YeniOgrenciID = @Yeni OUTPUT;
    INSERT INTO #TestSonuclari VALUES ('B-01', N'Yeni öğrenci kaydı + otomatik yerleştirme', NULL, NULL,
        CASE WHEN EXISTS (SELECT 1 FROM vw_AktifYerlesimler WHERE OgrenciID = @Yeni) THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        (SELECT CONCAT(AdSoyad, N' -> ', BlokAdi, N'-', OdaNo, N'/', YatakNo) FROM vw_AktifYerlesimler WHERE OgrenciID = @Yeni));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-01', N'Yeni öğrenci kaydı + otomatik yerleştirme', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-02: Oda değişikliği (sp_OdaDegistir) - eski yatak Boş, yeni yatak Dolu olmalı */
PRINT N'--- B-02 Oda değişikliği';
BEGIN TRY
    DECLARE @Eski INT, @YeniY INT;
    SELECT @Eski = YatakID FROM vw_AktifYerlesimler WHERE OgrenciID = 1;
    SELECT TOP (1) @YeniY = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID
    WHERE od.BlokID = 1 AND y.Durum = N'Boş' AND od.Durum = N'Aktif' ORDER BY od.OdaNo DESC, y.YatakNo;
    EXEC sp_OdaDegistir @OgrenciID = 1, @YeniYatakID = @YeniY, @Gerekce = N'Test: kat değişikliği talebi', @PersonelID = 2;
    INSERT INTO #TestSonuclari VALUES ('B-02', N'Oda değişikliği (yatak durumları otomatik güncellenir)', NULL, NULL,
        CASE WHEN (SELECT Durum FROM Yataklar WHERE YatakID = @Eski) = N'Boş'
              AND (SELECT Durum FROM Yataklar WHERE YatakID = @YeniY) = N'Dolu'
              AND EXISTS (SELECT 1 FROM OdaDegisiklikleri WHERE OgrenciID = 1 AND YeniYatakID = @YeniY)
             THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Eski yatak #', @Eski, N' = ', (SELECT Durum FROM Yataklar WHERE YatakID = @Eski),
               N', yeni yatak #', @YeniY, N' = ', (SELECT Durum FROM Yataklar WHERE YatakID = @YeniY)));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-02', N'Oda değişikliği', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-03: Kısmi ve tam ödeme - tahakkuk durumu trigger ile güncellenmeli */
PRINT N'--- B-03 Kısmi + tam ödeme';
BEGIN TRY
    DECLARE @T INT, @D1 NVARCHAR(15), @D2 NVARCHAR(15), @Kalan DECIMAL(10,2);
    SELECT @T = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 33 AND Donem = '2026-12';
    EXEC sp_OdemeYap @TahakkukID = @T, @Tutar = 1000, @OdemeYontemi = N'Kredi Kartı';
    SELECT @D1 = Durum FROM Tahakkuklar WHERE TahakkukID = @T;
    SELECT @Kalan = Kalan FROM vw_TahakkukOzet WHERE TahakkukID = @T;
    EXEC sp_OdemeYap @TahakkukID = @T, @Tutar = @Kalan, @OdemeYontemi = N'Nakit';
    SELECT @D2 = Durum FROM Tahakkuklar WHERE TahakkukID = @T;
    INSERT INTO #TestSonuclari VALUES ('B-03', N'Kısmi + tam ödeme, tahakkuk durumunun otomatik güncellenmesi', NULL, NULL,
        CASE WHEN @D1 = N'Kısmi Ödendi' AND @D2 = N'Ödendi' THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'1. ödeme sonrası: ', @D1, N' / 2. ödeme sonrası: ', @D2));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-03', N'Kısmi + tam ödeme', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-04: Ödeme iptali - tahakkuk durumu geri hesaplanmalı (DELETE trigger) */
PRINT N'--- B-04 Ödeme iptali';
BEGIN TRY
    DECLARE @T INT, @O INT, @D NVARCHAR(15);
    SELECT @T = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 33 AND Donem = '2026-12';
    SELECT @O = MAX(OdemeID) FROM Odemeler WHERE TahakkukID = @T;
    EXEC sp_OdemeIptal @OdemeID = @O;
    SELECT @D = Durum FROM Tahakkuklar WHERE TahakkukID = @T;
    INSERT INTO #TestSonuclari VALUES ('B-04', N'Ödeme iptali (tahakkuk durumu geri döner, log yazılır)', NULL, NULL,
        CASE WHEN @D = N'Kısmi Ödendi' AND EXISTS (SELECT 1 FROM IslemLoglari WHERE TabloAdi = N'Odemeler' AND IslemTipi = 'DELETE' AND KayitID = @O)
             THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'İptal sonrası tahakkuk durumu: ', @D));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-04', N'Ödeme iptali', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-05: İzin talebi oluşturma ve onaylama */
PRINT N'--- B-05 İzin talebi + onay';
BEGIN TRY
    DECLARE @Bas DATE = DATEADD(DAY, 10, CAST(GETDATE() AS DATE)), @IzinID INT;
    DECLARE @Bit DATE = DATEADD(DAY, 12, @Bas);
    EXEC sp_IzinTalebiOlustur @OgrenciID = 3, @IzinTuru = N'Resmi Tatil', @BaslangicTarihi = @Bas, @BitisTarihi = @Bit,
                              @GidilecekAdres = N'Samsun / Atakum, aile evi';
    SELECT @IzinID = MAX(IzinID) FROM Izinler WHERE OgrenciID = 3;
    EXEC sp_IzinKarar @IzinID = @IzinID, @PersonelID = 2, @Onay = 1;
    INSERT INTO #TestSonuclari VALUES ('B-05', N'İzin talebi oluşturma ve onaylama', NULL, NULL,
        CASE WHEN (SELECT Durum FROM Izinler WHERE IzinID = @IzinID) = N'Onaylandı' THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'İzin #', @IzinID, N' durumu: ', (SELECT Durum FROM Izinler WHERE IzinID = @IzinID)));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-05', N'İzin talebi + onay', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-06: Giriş-çıkış kaydı (çıkış ardından giriş) */
PRINT N'--- B-06 Giriş-çıkış';
BEGIN TRY
    DECLARE @Son NVARCHAR(5), @Ilk NVARCHAR(5);
    SELECT @Son = HareketTipi FROM vw_OgrenciSonHareket WHERE OgrenciID = 3;
    SET @Ilk = CASE WHEN @Son = N'Çıkış' THEN N'Giriş' ELSE N'Çıkış' END;
    EXEC sp_GirisCikisKaydet @OgrenciID = 3, @HareketTipi = @Ilk;
    INSERT INTO #TestSonuclari VALUES ('B-06', N'Giriş-çıkış kaydı (son hareketin tersi)', NULL, NULL,
        CASE WHEN (SELECT HareketTipi FROM vw_OgrenciSonHareket WHERE OgrenciID = 3) = @Ilk THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Önceki hareket: ', @Son, N', yeni hareket: ', @Ilk));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-06', N'Giriş-çıkış', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-07: Yeni oda ekleme - yataklar trigger ile otomatik oluşmalı */
PRINT N'--- B-07 Oda ekleme';
BEGIN TRY
    DECLARE @OdaID INT;
    EXEC sp_OdaEkle @BlokID = 1, @OdaNo = N'401', @Kat = 4, @OdaTipID = 3;
    SELECT @OdaID = OdaID FROM Odalar WHERE BlokID = 1 AND OdaNo = N'401';
    INSERT INTO #TestSonuclari VALUES ('B-07', N'Oda ekleme (kapasite kadar yatak otomatik oluşur)', NULL, NULL,
        CASE WHEN (SELECT COUNT(*) FROM Yataklar WHERE OdaID = @OdaID) = 3 THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'A-401 için oluşturulan yatak sayısı: ', (SELECT COUNT(*) FROM Yataklar WHERE OdaID = @OdaID)));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-07', N'Oda ekleme', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-08: Boş odayı bakıma alma ve bakımdan çıkarma */
PRINT N'--- B-08 Oda bakım durumu';
BEGIN TRY
    DECLARE @OdaID INT, @A INT, @B INT;
    SELECT @OdaID = OdaID FROM Odalar WHERE BlokID = 1 AND OdaNo = N'401';
    EXEC sp_OdaDurumDegistir @OdaID = @OdaID, @Durum = N'Bakımda';
    SELECT @A = COUNT(*) FROM Yataklar WHERE OdaID = @OdaID AND Durum = N'Arızalı';
    EXEC sp_OdaDurumDegistir @OdaID = @OdaID, @Durum = N'Aktif';
    SELECT @B = COUNT(*) FROM Yataklar WHERE OdaID = @OdaID AND Durum = N'Boş';
    INSERT INTO #TestSonuclari VALUES ('B-08', N'Oda bakım/aktif geçişi (yatak durumları otomatik)', NULL, NULL,
        CASE WHEN @A = 3 AND @B = 3 THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Bakımda arızalı yatak: ', @A, N', aktifte boş yatak: ', @B));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-08', N'Oda bakım durumu', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-09: Görev atama ve tamamlama - tamamlanma tarihi otomatik atanmalı */
PRINT N'--- B-09 Görev atama + tamamlama';
BEGIN TRY
    DECLARE @G INT, @Son DATE = DATEADD(DAY, 7, CAST(GETDATE() AS DATE));
    EXEC sp_GorevAta @PersonelID = 9, @GorevTanimi = N'Test: A-401 odasına perde takılması', @SonTarih = @Son, @Oncelik = N'Düşük', @BlokID = 1;
    SELECT @G = MAX(GorevID) FROM PersonelGorevleri;
    EXEC sp_GorevDurumGuncelle @GorevID = @G, @Durum = N'Tamamlandı';
    INSERT INTO #TestSonuclari VALUES ('B-09', N'Görev atama ve tamamlama (tarih otomatik)', NULL, NULL,
        CASE WHEN (SELECT TamamlanmaTarihi FROM PersonelGorevleri WHERE GorevID = @G) = CAST(GETDATE() AS DATE) THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Görev #', @G, N' tamamlanma tarihi: ', (SELECT TamamlanmaTarihi FROM PersonelGorevleri WHERE GorevID = @G)));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-09', N'Görev atama + tamamlama', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-10: Personel silme -> pasife alma (INSTEAD OF DELETE) */
PRINT N'--- B-10 Personel soft delete';
BEGIN TRY
    EXEC sp_PersonelPasifeAl @PersonelID = 5;
    INSERT INTO #TestSonuclari VALUES ('B-10', N'Personel silme isteği -> pasife alma (kayıt korunur)', NULL, NULL,
        CASE WHEN EXISTS (SELECT 1 FROM Personeller WHERE PersonelID = 5 AND Aktif = 0) THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        N'Personel #5 tabloda duruyor, Aktif = 0');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-10', N'Personel soft delete', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-11: Borcu olmayan öğrencinin ayrılışı - yatak boşalmalı, bekleyen izin reddedilmeli */
PRINT N'--- B-11 Yurttan ayrılış';
BEGIN TRY
    DECLARE @Yatak INT;
    SELECT @Yatak = YatakID FROM vw_AktifYerlesimler WHERE OgrenciID = 5;
    EXEC sp_OgrenciAyrilis @OgrenciID = 5, @AyrilisNedeni = N'Nakil', @Aciklama = N'Test: başka şehre nakil', @PersonelID = 1;
    INSERT INTO #TestSonuclari VALUES ('B-11', N'Ayrılış (yatak boşalır, durum Ayrıldı, bekleyen izin reddedilir)', NULL, NULL,
        CASE WHEN (SELECT Durum FROM Ogrenciler WHERE OgrenciID = 5) = N'Ayrıldı'
              AND (SELECT Durum FROM Yataklar WHERE YatakID = @Yatak) = N'Boş'
              AND NOT EXISTS (SELECT 1 FROM Izinler WHERE OgrenciID = 5 AND Durum = N'Beklemede')
             THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Öğrenci: ', (SELECT Durum FROM Ogrenciler WHERE OgrenciID = 5), N', yatak: ', (SELECT Durum FROM Yataklar WHERE YatakID = @Yatak)));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-11', N'Yurttan ayrılış', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-12: Geçmişi olmayan (hatalı girilmiş) öğrenci kaydının silinmesi */
PRINT N'--- B-12 Hatalı kaydın silinmesi';
BEGIN TRY
    DECLARE @Y INT;
    EXEC sp_OgrenciEkle '30234567802', N'Deneme', N'Kayit', 'E', '2006-01-01', '05303000002', N'deneme.kayit@ogr.local',
                        2, N'Fizik', 1, N'Veli Deneme', '05403000002', @YeniOgrenciID = @Y OUTPUT;
    EXEC sp_OgrenciSil @OgrenciID = @Y;
    INSERT INTO #TestSonuclari VALUES ('B-12', N'Geçmişi olmayan öğrenci kaydının silinmesi (INSTEAD OF DELETE)', NULL, NULL,
        CASE WHEN NOT EXISTS (SELECT 1 FROM Ogrenciler WHERE OgrenciID = @Y) THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(N'Öğrenci #', @Y, N' silindi ve loglandı'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-12', N'Hatalı kaydın silinmesi', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-13: Aylık tahakkuk oluşturma ve tekrar çalıştırmada mükerrer kayıt oluşmaması */
PRINT N'--- B-13 Aylık tahakkuk';
BEGIN TRY
    DECLARE @Ilk INT, @Ikinci INT;
    DECLARE @Donem CHAR(7) = FORMAT(DATEADD(MONTH, 1, GETDATE()), 'yyyy-MM');
    DECLARE @Sonuc TABLE (Adet INT);
    INSERT INTO @Sonuc EXEC sp_AylikTahakkukOlustur @Donem = @Donem;
    SELECT @Ilk = Adet FROM @Sonuc; DELETE FROM @Sonuc;
    INSERT INTO @Sonuc EXEC sp_AylikTahakkukOlustur @Donem = @Donem;
    SELECT @Ikinci = Adet FROM @Sonuc;
    INSERT INTO #TestSonuclari VALUES ('B-13', N'Aylık tahakkuk oluşturma (tekrar çalıştırmada mükerrer yok)', NULL, NULL,
        CASE WHEN @Ilk > 0 AND @Ikinci = 0 THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        CONCAT(@Donem, N': ilk çalıştırma ', @Ilk, N' kayıt, ikinci çalıştırma ', @Ikinci, N' kayıt'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES ('B-13', N'Aylık tahakkuk', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-14: Raporlama prosedürleri */
PRINT N'--- B-14 Raporlama prosedürleri';
BEGIN TRY
    EXEC sp_DolulukRaporu;
    EXEC sp_BorcluOgrenciler @MinBorc = 5000;
    EXEC sp_OgrenciHesapOzeti @OgrenciID = 16;
    INSERT INTO #TestSonuclari VALUES ('B-14', N'Raporlama prosedürleri (doluluk, borçlu, hesap özeti)', NULL, NULL, N'BAŞARILI', N'Rapor sonuç kümeleri üretildi');
END TRY
BEGIN CATCH
    INSERT INTO #TestSonuclari VALUES ('B-14', N'Raporlama', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

/* B-15: Yönetici ve öğrenci girişi (doğru bilgiler) */
PRINT N'--- B-15 Yönetici ve öğrenci girişi';
BEGIN TRY
    DECLARE @TC CHAR(11), @Dogum DATE;
    SELECT @TC = TCKimlikNo, @Dogum = DogumTarihi FROM Ogrenciler WHERE OgrenciID = 1;
    EXEC sp_YoneticiGiris @KullaniciAdi = N'admin', @Sifre = N'admin123';
    EXEC sp_OgrenciGiris @TCKimlikNo = @TC, @DogumTarihi = @Dogum;
    INSERT INTO #TestSonuclari VALUES ('B-15', N'Yönetici (admin) ve öğrenci (T.C. + doğum tarihi) girişi', NULL, NULL,
        CASE WHEN (SELECT SonGiris FROM Yoneticiler WHERE KullaniciAdi = N'admin') IS NOT NULL THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END,
        N'İki giriş de kabul edildi');
END TRY
BEGIN CATCH
    INSERT INTO #TestSonuclari VALUES ('B-15', N'Yönetici ve öğrenci girişi', NULL, ERROR_NUMBER(), N'BAŞARISIZ', ERROR_MESSAGE());
END CATCH
GO

-- BÖLÜM 2 - HATALI İŞLEM TESTLERİ (ENGELLENMESİ BEKLENİR)
-- Şablon: işlem denenir; hata alınmazsa BAŞARISIZ, beklenen hata
-- numarası alınırsa BAŞARILI kaydedilir.

/* H-01: Erkek öğrenciyi kız bloğuna yerleştirme (T5) */
DECLARE @No VARCHAR(5) = 'H-01', @Ad NVARCHAR(150) = N'Erkek öğrenciyi kız bloğuna yerleştirme', @Bek INT = 50014;
BEGIN TRY
    DECLARE @Y INT;
    SELECT TOP (1) @Y = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID WHERE od.BlokID = 2 AND y.Durum = N'Boş';
    INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (20, @Y);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-02: Dolu yatağa yerleştirme (SP kontrolü) */
DECLARE @No VARCHAR(5) = 'H-02', @Ad NVARCHAR(150) = N'Dolu yatağa yerleştirme (sp_OgrenciYerlestir)', @Bek INT = 51005;
BEGIN TRY
    DECLARE @Y INT;
    SELECT @Y = YatakID FROM vw_AktifYerlesimler WHERE OgrenciID = 2;
    EXEC sp_OgrenciYerlestir @OgrenciID = 20, @YatakID = @Y;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-03: Dolu yatağa doğrudan INSERT (filtreli UNIQUE index) */
DECLARE @No VARCHAR(5) = 'H-03', @Ad NVARCHAR(150) = N'Dolu yatağa doğrudan kayıt (filtreli UNIQUE index)', @Bek INT = 2601;
BEGIN TRY
    DECLARE @Y INT;
    SELECT @Y = YatakID FROM vw_AktifYerlesimler WHERE OgrenciID = 2;
    INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (20, @Y);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-04: Bakımdaki odaya yerleştirme (T5) */
DECLARE @No VARCHAR(5) = 'H-04', @Ad NVARCHAR(150) = N'Bakımdaki odanın (arızalı) yatağına yerleştirme', @Bek INT = 50012;
BEGIN TRY
    DECLARE @Y INT;
    SELECT TOP (1) @Y = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID WHERE od.Durum = N'Bakımda';
    INSERT INTO Yerlestirmeler (OgrenciID, YatakID) VALUES (40, @Y);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-05: Kalan borçtan fazla ödeme (SP kontrolü) */
DECLARE @No VARCHAR(5) = 'H-05', @Ad NVARCHAR(150) = N'Kalan borçtan fazla ödeme (sp_OdemeYap)', @Bek INT = 51063;
BEGIN TRY
    DECLARE @T INT;
    SELECT @T = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 16 AND Donem = '2026-12';
    EXEC sp_OdemeYap @TahakkukID = @T, @Tutar = 99999;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-06: Fazla ödemenin doğrudan INSERT ile girilmesi (T8) */
DECLARE @No VARCHAR(5) = 'H-06', @Ad NVARCHAR(150) = N'Fazla ödemenin doğrudan tabloya girilmesi (trigger)', @Bek INT = 50020;
BEGIN TRY
    DECLARE @T INT;
    SELECT @T = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 1 AND Donem = '2026-09';
    INSERT INTO Odemeler (TahakkukID, Tutar) VALUES (@T, 100);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-07: Negatif ödeme tutarı (CHECK kısıtı) */
DECLARE @No VARCHAR(5) = 'H-07', @Ad NVARCHAR(150) = N'Negatif ödeme tutarı (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    DECLARE @T INT;
    SELECT @T = TahakkukID FROM Tahakkuklar WHERE OgrenciID = 16 AND Donem = '2026-12';
    INSERT INTO Odemeler (TahakkukID, Tutar) VALUES (@T, -250);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-08: Borçlu öğrencinin ayrılışı (SP kontrolü) */
DECLARE @No VARCHAR(5) = 'H-08', @Ad NVARCHAR(150) = N'Borçlu öğrencinin ayrılışı (sp_OgrenciAyrilis)', @Bek INT = 51112;
BEGIN TRY
    EXEC sp_OgrenciAyrilis @OgrenciID = 16, @AyrilisNedeni = N'Kendi İsteği';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-09: Borçlu öğrencinin ayrılışı doğrudan INSERT ile (T18) */
DECLARE @No VARCHAR(5) = 'H-09', @Ad NVARCHAR(150) = N'Borçlu öğrencinin ayrılış kaydı doğrudan tabloya (trigger)', @Bek INT = 50061;
BEGIN TRY
    INSERT INTO Ayrilislar (OgrenciID, AyrilisNedeni) VALUES (16, N'Diğer');
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-10: Geçmişi olan öğrencinin silinmesi (T12 - INSTEAD OF DELETE) */
DECLARE @No VARCHAR(5) = 'H-10', @Ad NVARCHAR(150) = N'Geçmiş kaydı olan öğrencinin silinmesi', @Bek INT = 50030;
BEGIN TRY
    EXEC sp_OgrenciSil @OgrenciID = 6;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-11: Yerleştirme geçmişinin silinmesi (T7) */
DECLARE @No VARCHAR(5) = 'H-11', @Ad NVARCHAR(150) = N'Yerleştirme (konaklama) geçmişinin silinmesi', @Bek INT = 50017;
BEGIN TRY
    DELETE FROM Yerlestirmeler WHERE OgrenciID = 10;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-12: İçinde öğrenci olan odayı bakıma alma (T2) */
DECLARE @No VARCHAR(5) = 'H-12', @Ad NVARCHAR(150) = N'İçinde öğrenci kalan odanın bakıma alınması', @Bek INT = 50003;
BEGIN TRY
    DECLARE @Oda INT;
    SELECT @Oda = OdaID FROM vw_AktifYerlesimler WHERE OgrenciID = 21;
    EXEC sp_OdaDurumDegistir @OdaID = @Oda, @Durum = N'Bakımda';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-13: Art arda iki aynı hareket (T14) */
DECLARE @No VARCHAR(5) = 'H-13', @Ad NVARCHAR(150) = N'Art arda iki aynı tip giriş-çıkış hareketi', @Bek INT = 50042;
BEGIN TRY
    DECLARE @Son NVARCHAR(5);
    SELECT @Son = HareketTipi FROM vw_OgrenciSonHareket WHERE OgrenciID = 3;
    EXEC sp_GirisCikisKaydet @OgrenciID = 3, @HareketTipi = @Son;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-14: Ayrılmış öğrenci için giriş-çıkış (T14) */
DECLARE @No VARCHAR(5) = 'H-14', @Ad NVARCHAR(150) = N'Yurttan ayrılmış öğrenci için giriş kaydı', @Bek INT = 50040;
BEGIN TRY
    EXEC sp_GirisCikisKaydet @OgrenciID = 10, @HareketTipi = N'Giriş';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-15: Tarihleri çakışan izin talebi (T16) */
DECLARE @No VARCHAR(5) = 'H-15', @Ad NVARCHAR(150) = N'Mevcut izinle tarihi çakışan izin talebi', @Bek INT = 50051;
BEGIN TRY
    INSERT INTO Izinler (OgrenciID, IzinTuru, BaslangicTarihi, BitisTarihi, GidilecekAdres)
    VALUES (21, N'Diğer', '2027-01-01', '2027-01-03', N'İstanbul / Beşiktaş');
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-16: Sonuçlanmış iznin değiştirilmesi (T17) */
DECLARE @No VARCHAR(5) = 'H-16', @Ad NVARCHAR(150) = N'Reddedilmiş iznin onaylanmaya çalışılması', @Bek INT = 50052;
BEGIN TRY
    DECLARE @Iz INT;
    SELECT TOP (1) @Iz = IzinID FROM Izinler WHERE Durum = N'Reddedildi';
    EXEC sp_IzinKarar @IzinID = @Iz, @PersonelID = 1, @Onay = 1;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-17: Geçersiz T.C. kimlik numarası (CHECK) */
DECLARE @No VARCHAR(5) = 'H-17', @Ad NVARCHAR(150) = N'Harf içeren T.C. kimlik numarası (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    EXEC sp_OgrenciEkle '12345ABC901', N'Hatalı', N'Kayıt', 'E', '2006-01-01', '05303000009', N'hatali.tc@ogr.local',
                        1, N'Fizik', 1, N'Veli', '05403000009';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-18: Aynı T.C. ile ikinci kayıt (UNIQUE) */
DECLARE @No VARCHAR(5) = 'H-18', @Ad NVARCHAR(150) = N'Aynı T.C. kimlik numarası ile ikinci kayıt (UNIQUE kısıtı)', @Bek INT = 2627;
BEGIN TRY
    INSERT INTO Ogrenciler (TCKimlikNo, Ad, Soyad, Cinsiyet, DogumTarihi, Telefon, Eposta, UniversiteID, Bolum, VeliAdSoyad, VeliTelefon)
    VALUES ('10234567801', N'Kopya', N'KAYIT', 'E', '2005-01-01', '05303000010', N'kopya@ogr.local', 1, N'Fizik', N'Veli', '05403000010');
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-19: 16 yaşından küçük öğrenci (CHECK) */
DECLARE @No VARCHAR(5) = 'H-19', @Ad NVARCHAR(150) = N'16 yaşından küçük öğrenci kaydı (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    EXEC sp_OgrenciEkle '30234567809', N'Küçük', N'Yaş', 'E', '2015-01-01', '05303000011', N'kucuk.yas@ogr.local',
                        1, N'Fizik', 1, N'Veli', '05403000011';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-20: Açık görevi olan personeli pasife alma (T21) */
DECLARE @No VARCHAR(5) = 'H-20', @Ad NVARCHAR(150) = N'Açık görevi olan personelin pasife alınması', @Bek INT = 50070;
BEGIN TRY
    EXEC sp_PersonelPasifeAl @PersonelID = 8;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-21: Pasif personele görev atama (T22) */
DECLARE @No VARCHAR(5) = 'H-21', @Ad NVARCHAR(150) = N'Pasif personele görev atanması', @Bek INT = 50071;
BEGIN TRY
    DECLARE @Son DATE = DATEADD(DAY, 3, CAST(GETDATE() AS DATE));
    EXEC sp_GorevAta @PersonelID = 10, @GorevTanimi = N'Test görevi', @SonTarih = @Son;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-22: Ödeme kaydının güncellenmesi (T9) */
DECLARE @No VARCHAR(5) = 'H-22', @Ad NVARCHAR(150) = N'Ödeme kaydının sonradan güncellenmesi', @Bek INT = 50021;
BEGIN TRY
    UPDATE Odemeler SET Tutar = Tutar - 1 WHERE OdemeID = 1;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-23: Öğrenci durumunu elle 'Ayrıldı' yapma (T13) */
DECLARE @No VARCHAR(5) = 'H-23', @Ad NVARCHAR(150) = N'Öğrenci durumunun ayrılış işlemi olmadan değiştirilmesi', @Bek INT = 50032;
BEGIN TRY
    UPDATE Ogrenciler SET Durum = N'Ayrıldı' WHERE OgrenciID = 7;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-24: Blok kat sayısını aşan oda (T1) */
DECLARE @No VARCHAR(5) = 'H-24', @Ad NVARCHAR(150) = N'Bloğun kat sayısını aşan katta oda tanımlama', @Bek INT = 50001;
BEGIN TRY
    EXEC sp_OdaEkle @BlokID = 3, @OdaNo = N'901', @Kat = 9, @OdaTipID = 2;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-25: Tahakkuk tutarını ödemelerin altına düşürme (T11) */
DECLARE @No VARCHAR(5) = 'H-25', @Ad NVARCHAR(150) = N'Tahakkuk tutarının yapılan ödemelerin altına düşürülmesi', @Bek INT = 50023;
BEGIN TRY
    UPDATE Tahakkuklar SET Tutar = 100 WHERE OgrenciID = 1 AND Donem = '2026-09';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-26: Ayrılış kaydının silinmesi (T19) */
DECLARE @No VARCHAR(5) = 'H-26', @Ad NVARCHAR(150) = N'Ayrılış kaydının silinmesi (geri alınması)', @Bek INT = 50063;
BEGIN TRY
    DELETE FROM Ayrilislar WHERE OgrenciID = 10;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-27: Giriş-çıkış kaydının silinmesi (T15) */
DECLARE @No VARCHAR(5) = 'H-27', @Ad NVARCHAR(150) = N'Giriş-çıkış kayıtlarının silinmesi', @Bek INT = 50043;
BEGIN TRY
    DELETE FROM GirisCikislar WHERE OgrenciID = 3;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-28: Dolu yatağın elle 'Boş' yapılması (T4) */
DECLARE @No VARCHAR(5) = 'H-28', @Ad NVARCHAR(150) = N'Öğrenci kalan yatağın durumunun elle Boş yapılması', @Bek INT = 50005;
BEGIN TRY
    UPDATE Yataklar SET Durum = N'Boş' WHERE YatakID = (SELECT YatakID FROM vw_AktifYerlesimler WHERE OgrenciID = 7);
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-29: 12 haneli T.C. ile öğrenci kaydı (kolon uzunluğu) */
DECLARE @No VARCHAR(5) = 'H-29', @Ad NVARCHAR(150) = N'12 haneli T.C. kimlik numarası ile öğrenci kaydı', @Bek INT = 2628;
BEGIN TRY
    EXEC sp_OgrenciEkle '302345678101', N'Uzun', N'TC', 'E', '2005-01-01', '05303000012', N'uzun.tc@ogr.local',
                        1, N'Fizik', 1, N'Veli', '05403000012';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-30: 40 yaşından büyük öğrenci (CHECK) */
DECLARE @No VARCHAR(5) = 'H-30', @Ad NVARCHAR(150) = N'40 yaşından büyük öğrenci kaydı (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    EXEC sp_OgrenciEkle '30234567810', N'Yaşlı', N'Kayıt', 'E', '1900-01-01', '05303000013', N'yasli.kayit@ogr.local',
                        1, N'Fizik', 1, N'Veli', '05403000013';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-31: Adında rakam olan öğrenci (CHECK) */
DECLARE @No VARCHAR(5) = 'H-31', @Ad NVARCHAR(150) = N'Adında rakam olan öğrenci kaydı (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    EXEC sp_OgrenciEkle '30234567811', N'Ali3', N'Rakam', 'E', '2005-01-01', '05303000014', N'ali3.rakam@ogr.local',
                        1, N'Fizik', 1, N'Veli', '05403000014';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-32: Soyadında rakam olan personel (CHECK) */
DECLARE @No VARCHAR(5) = 'H-32', @Ad NVARCHAR(150) = N'Soyadında rakam olan personel kaydı (CHECK kısıtı)', @Bek INT = 547;
BEGIN TRY
    EXEC sp_PersonelEkle '30234567812', N'Deneme', N'Personel7', 1, '05303000015', N'personel7@yurt.local', 30000;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-33: Yanlış şifre ile yönetici girişi (sp_YoneticiGiris) */
DECLARE @No VARCHAR(5) = 'H-33', @Ad NVARCHAR(150) = N'Yanlış şifre ile yönetici girişi', @Bek INT = 51205;
BEGIN TRY
    EXEC sp_YoneticiGiris @KullaniciAdi = N'admin', @Sifre = N'yanlis';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-34: Yanlış doğum tarihi ile öğrenci girişi (sp_OgrenciGiris) */
DECLARE @No VARCHAR(5) = 'H-34', @Ad NVARCHAR(150) = N'Yanlış doğum tarihi ile öğrenci girişi', @Bek INT = 51210;
BEGIN TRY
    DECLARE @TC CHAR(11) = (SELECT TCKimlikNo FROM Ogrenciler WHERE OgrenciID = 1);
    EXEC sp_OgrenciGiris @TCKimlikNo = @TC, @DogumTarihi = '1990-01-01';
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

/* H-35: Yurttan ayrılmış öğrencinin girişi (sp_OgrenciGiris) */
DECLARE @No VARCHAR(5) = 'H-35', @Ad NVARCHAR(150) = N'Yurttan ayrılmış öğrencinin sisteme girişi', @Bek INT = 51211;
BEGIN TRY
    DECLARE @TC CHAR(11), @Dogum DATE;
    SELECT @TC = TCKimlikNo, @Dogum = DogumTarihi FROM Ogrenciler WHERE OgrenciID = 10;
    EXEC sp_OgrenciGiris @TCKimlikNo = @TC, @DogumTarihi = @Dogum;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, NULL, N'BAŞARISIZ', N'İşlem engellenmedi');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT INTO #TestSonuclari VALUES (@No, @Ad, @Bek, ERROR_NUMBER(), CASE WHEN ERROR_NUMBER() = @Bek THEN N'BAŞARILI' ELSE N'BAŞARISIZ' END, ERROR_MESSAGE());
END CATCH
GO

-- ÖZET
PRINT N'=================== TEST SONUÇLARI ===================';
SELECT No, Test, BeklenenHata, AlinanHata, Sonuc, Mesaj FROM #TestSonuclari ORDER BY No;
SELECT COUNT(*) AS ToplamTest,
       SUM(CASE WHEN Sonuc = N'BAŞARILI' THEN 1 ELSE 0 END) AS Basarili,
       SUM(CASE WHEN Sonuc = N'BAŞARISIZ' THEN 1 ELSE 0 END) AS Basarisiz
FROM #TestSonuclari;
GO
