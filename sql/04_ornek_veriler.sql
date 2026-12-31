USE YurtYonetimDB;
GO
SET NOCOUNT ON;
GO

-- Üniversiteler
INSERT INTO Universiteler (UniversiteAdi, Sehir) VALUES
 (N'Sakarya Üniversitesi',                     N'Sakarya'),
 (N'Sakarya Uygulamalı Bilimler Üniversitesi', N'Sakarya'),
 (N'Kocaeli Üniversitesi',                     N'Kocaeli'),
 (N'Düzce Üniversitesi',                       N'Düzce'),
 (N'Bilecik Şeyh Edebali Üniversitesi',        N'Bilecik'),
 (N'İstanbul Teknik Üniversitesi',             N'İstanbul'),
 (N'Anadolu Üniversitesi',                     N'Eskişehir'),
 (N'Bursa Teknik Üniversitesi',                N'Bursa');
GO

-- Bloklar
INSERT INTO Bloklar (BlokAdi, Cinsiyet, KatSayisi) VALUES
 (N'A', 'E', 4),
 (N'B', 'K', 4),
 (N'C', 'K', 3);
GO

-- Oda tipleri
INSERT INTO OdaTipleri (TipAdi, Kapasite, AylikUcret, Aciklama) VALUES
 (N'Tek Kişilik', 1, 9500.00, N'Banyolu, çalışma masalı'),
 (N'İki Kişilik', 2, 7500.00, N'Banyolu, balkonlu'),
 (N'Üç Kişilik',  3, 6000.00, N'Banyolu'),
 (N'Dört Kişilik',4, 5000.00, N'Ortak banyo');
GO

-- Odalar (yataklar trigger ile otomatik oluşur)
INSERT INTO Odalar (BlokID, OdaNo, Kat, OdaTipID) VALUES
 -- A Blok (Erkek)
 (1, N'101', 1, 2), (1, N'102', 1, 2), (1, N'103', 1, 3), (1, N'104', 1, 4),
 (1, N'201', 2, 1), (1, N'202', 2, 2), (1, N'203', 2, 3), (1, N'204', 2, 4),
 (1, N'301', 3, 2), (1, N'302', 3, 3),
 -- B Blok (Kız)
 (2, N'101', 1, 2), (2, N'102', 1, 2), (2, N'103', 1, 3), (2, N'104', 1, 4),
 (2, N'201', 2, 1), (2, N'202', 2, 2), (2, N'203', 2, 3), (2, N'204', 2, 4),
 (2, N'301', 3, 2), (2, N'302', 3, 3),
 -- C Blok (Kız)
 (3, N'101', 1, 1), (3, N'102', 1, 1), (3, N'201', 2, 2), (3, N'202', 2, 4), (3, N'301', 3, 3);
GO

-- Unvanlar ve personel
INSERT INTO Unvanlar (UnvanAdi) VALUES
 (N'Yurt Müdürü'), (N'Müdür Yardımcısı'), (N'Muhasebe Sorumlusu'), (N'Güvenlik Görevlisi'),
 (N'Temizlik Personeli'), (N'Teknik Personel'), (N'Yemekhane Personeli');
GO

INSERT INTO Personeller (TCKimlikNo, Ad, Soyad, UnvanID, Telefon, Eposta, IseGirisTarihi, Maas) VALUES
 ('31245678902', N'Hakan',   N'YURTSEVER', 1, '05321110001', N'hakan.yurtsever@yurt.local',   '2018-03-01', 62000),
 ('31245678914', N'Sevgi',   N'ALTUN',     2, '05321110002', N'sevgi.altun@yurt.local',       '2019-09-01', 48000),
 ('31245678926', N'Tuncay',  N'KARACA',    3, '05321110003', N'tuncay.karaca@yurt.local',     '2020-01-15', 41000),
 ('31245678938', N'Recep',   N'TAŞ',       4, '05321110004', N'recep.tas@yurt.local',         '2021-06-01', 32000),
 ('31245678940', N'Gökhan',  N'ER',        4, '05321110005', N'gokhan.er@yurt.local',         '2022-02-01', 32000),
 ('31245678952', N'Nuray',   N'SEVİNÇ',    5, '05321110006', N'nuray.sevinc@yurt.local',      '2020-10-01', 28000),
 ('31245678964', N'Hatice',  N'GÜL',       5, '05321110007', N'hatice.gul@yurt.local',        '2023-04-01', 28000),
 ('31245678976', N'İsmail',  N'USTA',      6, '05321110008', N'ismail.usta@yurt.local',       '2019-05-01', 36000),
 ('31245678988', N'Volkan',  N'DEMİRCİ',   6, '05321110009', N'volkan.demirci@yurt.local',    '2024-01-08', 34000),
 ('31245678990', N'Kadir',   N'AŞÇI',      7, '05321110010', N'kadir.asci@yurt.local',        '2021-09-01', 30000);
GO

-- Öğrenciler (1-20 Erkek, 21-40 Kız)
INSERT INTO Ogrenciler (TCKimlikNo, Ad, Soyad, Cinsiyet, DogumTarihi, Telefon, Eposta, UniversiteID, Bolum, SinifDuzeyi, VeliAdSoyad, VeliTelefon, KayitTarihi) VALUES
 ('10234567801', N'Ahmet',   N'YILMAZ',   'E', '2005-04-12', '05301000001', N'ahmet.yilmaz@ogr.local',   1, N'Bilgisayar Mühendisliği',        2, N'Kemal Yılmaz',    '05401000001', '2026-09-01'),
 ('10234567802', N'Mehmet',  N'KAYA',     'E', '2004-11-03', '05301000002', N'mehmet.kaya@ogr.local',    1, N'Endüstri Mühendisliği',          3, N'Hasan Kaya',      '05401000002', '2026-09-01'),
 ('10234567803', N'Mustafa', N'DEMİR',    'E', '2006-01-25', '05301000003', N'mustafa.demir@ogr.local',  2, N'İnşaat Mühendisliği',            1, N'Osman Demir',     '05401000003', '2026-09-02'),
 ('10234567804', N'Ali',     N'ÇELİK',    'E', '2005-07-30', '05301000004', N'ali.celik@ogr.local',      3, N'Hukuk',                          2, N'Veli Çelik',      '05401000004', '2026-09-02'),
 ('10234567805', N'Hüseyin', N'ŞAHİN',    'E', '2003-09-14', '05301000005', N'huseyin.sahin@ogr.local',  1, N'Tıp',                            4, N'İbrahim Şahin',   '05401000005', '2026-09-03'),
 ('10234567806', N'Emre',    N'YILDIZ',   'E', '2006-03-08', '05301000006', N'emre.yildiz@ogr.local',    4, N'İşletme',                        1, N'Ramazan Yıldız',  '05401000006', '2026-09-03'),
 ('10234567807', N'Burak',   N'AYDIN',    'E', '2005-12-19', '05301000007', N'burak.aydin@ogr.local',    1, N'Elektrik-Elektronik Mühendisliği', 2, N'Yaşar Aydın',  '05401000007', '2026-09-04'),
 ('10234567808', N'Can',     N'ÖZTÜRK',   'E', '2004-05-21', '05301000008', N'can.ozturk@ogr.local',     5, N'Psikoloji',                      3, N'Cengiz Öztürk',   '05401000008', '2026-09-04'),
 ('10234567809', N'Murat',   N'ARSLAN',   'E', '2006-08-02', '05301000009', N'murat.arslan@ogr.local',   2, N'Bilgisayar Mühendisliği',        1, N'Sedat Arslan',    '05401000009', '2026-09-05'),
 ('10234567810', N'Oğuz',    N'DOĞAN',    'E', '2003-02-27', '05301000010', N'oguz.dogan@ogr.local',     1, N'Matematik',                      4, N'Erol Doğan',      '05401000010', '2026-09-05'),
 ('10234567811', N'Kerem',   N'KILIÇ',    'E', '2005-10-10', '05301000011', N'kerem.kilic@ogr.local',    6, N'Bilgisayar Mühendisliği',        2, N'Necati Kılıç',    '05401000011', '2026-09-06'),
 ('10234567812', N'Yusuf',   N'ASLAN',    'E', '2006-06-16', '05301000012', N'yusuf.aslan@ogr.local',    1, N'İşletme',                        1, N'Halil Aslan',     '05401000012', '2026-09-06'),
 ('10234567813', N'Eren',    N'KOÇ',      'E', '2004-12-01', '05301000013', N'eren.koc@ogr.local',       3, N'Endüstri Mühendisliği',          3, N'Selim Koç',       '05401000013', '2026-09-07'),
 ('10234567814', N'Furkan',  N'KURT',     'E', '2005-01-09', '05301000014', N'furkan.kurt@ogr.local',    1, N'Hukuk',                          2, N'Adem Kurt',       '05401000014', '2026-09-07'),
 ('10234567815', N'Berk',    N'ÖZDEMİR',  'E', '2006-04-04', '05301000015', N'berk.ozdemir@ogr.local',   7, N'Psikoloji',                      1, N'Levent Özdemir',  '05401000015', '2026-09-08'),
 ('10234567816', N'Serkan',  N'POLAT',    'E', '2004-08-18', '05301000016', N'serkan.polat@ogr.local',   1, N'İnşaat Mühendisliği',            3, N'Nihat Polat',     '05401000016', '2026-09-08'),
 ('10234567817', N'Onur',    N'ERDOĞAN',  'E', '2005-11-29', '05301000017', N'onur.erdogan@ogr.local',   8, N'Elektrik-Elektronik Mühendisliği', 2, N'Metin Erdoğan', '05401000017', '2026-09-09'),
 ('10234567818', N'Batuhan', N'GÜNEŞ',    'E', '2006-02-13', '05301000018', N'batuhan.gunes@ogr.local',  2, N'Bilgisayar Mühendisliği',        1, N'Ferhat Güneş',    '05401000018', '2026-09-28'),
 ('10234567819', N'Arda',    N'AKSOY',    'E', '2007-05-05', '05301000019', N'arda.aksoy@ogr.local',     1, N'Matematik',                      0, N'Tamer Aksoy',     '05401000019', '2026-12-15'),
 ('10234567820', N'Kaan',    N'BULUT',    'E', '2007-09-22', '05301000020', N'kaan.bulut@ogr.local',     4, N'İşletme',                        0, N'Orhan Bulut',     '05401000020', '2026-12-18'),
 ('20234567801', N'Ayşe',    N'KARA',     'K', '2005-03-17', '05302000001', N'ayse.kara@ogr.local',      1, N'Tıp',                            2, N'Mahmut Kara',     '05402000001', '2026-09-01'),
 ('20234567802', N'Zeynep',  N'ŞİMŞEK',   'K', '2004-06-11', '05302000002', N'zeynep.simsek@ogr.local',  1, N'Hemşirelik',                     3, N'Ercan Şimşek',    '05402000002', '2026-09-01'),
 ('20234567803', N'Elif',    N'ÇETİN',    'K', '2006-10-07', '05302000003', N'elif.cetin@ogr.local',     2, N'Bilgisayar Mühendisliği',        1, N'Bülent Çetin',    '05402000003', '2026-09-02'),
 ('20234567804', N'Fatma',   N'YALÇIN',   'K', '2005-01-23', '05302000004', N'fatma.yalcin@ogr.local',   3, N'Hukuk',                          2, N'Recai Yalçın',    '05402000004', '2026-09-02'),
 ('20234567805', N'Merve',   N'TEKİN',    'K', '2003-12-30', '05302000005', N'merve.tekin@ogr.local',    1, N'Psikoloji',                      4, N'Ünal Tekin',      '05402000005', '2026-09-03'),
 ('20234567806', N'Esra',    N'ACAR',     'K', '2006-07-15', '05302000006', N'esra.acar@ogr.local',      4, N'İşletme',                        1, N'Fikret Acar',     '05402000006', '2026-09-03'),
 ('20234567807', N'Büşra',   N'ÜNAL',     'K', '2005-05-02', '05302000007', N'busra.unal@ogr.local',     1, N'Endüstri Mühendisliği',          2, N'Sabri Ünal',      '05402000007', '2026-09-04'),
 ('20234567808', N'Selin',   N'KORKMAZ',  'K', '2004-09-09', '05302000008', N'selin.korkmaz@ogr.local',  5, N'Matematik',                      3, N'Cemal Korkmaz',   '05402000008', '2026-09-04'),
 ('20234567809', N'Ceren',   N'ÖZKAN',    'K', '2006-11-26', '05302000009', N'ceren.ozkan@ogr.local',    2, N'Elektrik-Elektronik Mühendisliği', 1, N'Rıza Özkan',    '05402000009', '2026-09-05'),
 ('20234567810', N'Ece',     N'AKTAŞ',    'K', '2005-08-14', '05302000010', N'ece.aktas@ogr.local',      1, N'Hemşirelik',                     2, N'Kenan Aktaş',     '05402000010', '2026-09-05'),
 ('20234567811', N'Derya',   N'UÇAR',     'K', '2004-04-20', '05302000011', N'derya.ucar@ogr.local',     6, N'İnşaat Mühendisliği',            3, N'Şükrü Uçar',      '05402000011', '2026-09-06'),
 ('20234567812', N'Gizem',   N'KAPLAN',   'K', '2006-01-31', '05302000012', N'gizem.kaplan@ogr.local',   1, N'Tıp',                            1, N'Zeki Kaplan',     '05402000012', '2026-09-06'),
 ('20234567813', N'Damla',   N'BOZKURT',  'K', '2005-06-06', '05302000013', N'damla.bozkurt@ogr.local',  3, N'Psikoloji',                      2, N'Tarık Bozkurt',   '05402000013', '2026-09-28'),
 ('20234567814', N'İrem',    N'AVCI',     'K', '2004-10-28', '05302000014', N'irem.avci@ogr.local',      1, N'İşletme',                        3, N'Nevzat Avcı',     '05402000014', '2026-09-28'),
 ('20234567815', N'Sena',    N'TURAN',    'K', '2006-05-19', '05302000015', N'sena.turan@ogr.local',     7, N'Bilgisayar Mühendisliği',        1, N'Hilmi Turan',     '05402000015', '2026-09-29'),
 ('20234567816', N'Melis',   N'IŞIK',     'K', '2005-02-08', '05302000016', N'melis.isik@ogr.local',     1, N'Hukuk',                          2, N'Burhan Işık',     '05402000016', '2026-09-29'),
 ('20234567817', N'Nehir',   N'SARI',     'K', '2006-09-03', '05302000017', N'nehir.sari@ogr.local',     8, N'Matematik',                      1, N'Kazım Sarı',      '05402000017', '2026-09-30'),
 ('20234567818', N'Defne',   N'DUMAN',    'K', '2005-12-12', '05302000018', N'defne.duman@ogr.local',    2, N'Hemşirelik',                     2, N'Ahmet Duman',     '05402000018', '2026-09-30'),
 ('20234567819', N'Buse',    N'COŞKUN',   'K', '2007-03-27', '05302000019', N'buse.coskun@ogr.local',    1, N'Endüstri Mühendisliği',          0, N'Sinan Coşkun',    '05402000019', '2026-12-16'),
 ('20234567820', N'Aslı',    N'ERTÜRK',   'K', '2007-07-07', '05302000020', N'asli.erturk@ogr.local',    3, N'İşletme',                        0, N'Yavuz Ertürk',    '05402000020', '2026-12-19');
GO

-- Yerleştirmeler (trigger yatakları 'Dolu' yapar)
INSERT INTO Yerlestirmeler (OgrenciID, YatakID, BaslangicTarihi)
SELECT v.OgrenciID, y.YatakID, v.Tarih
FROM (VALUES
  ( 1,N'A',N'101','A','2026-09-10'),( 2,N'A',N'101','B','2026-09-10'),( 3,N'A',N'102','A','2026-09-11'),
  ( 4,N'A',N'102','B','2026-09-11'),( 5,N'A',N'103','A','2026-09-12'),( 6,N'A',N'103','B','2026-09-12'),
  ( 7,N'A',N'103','C','2026-09-13'),( 8,N'A',N'104','A','2026-09-13'),( 9,N'A',N'104','B','2026-09-14'),
  (10,N'A',N'104','C','2026-09-14'),(11,N'A',N'201','A','2026-09-15'),(12,N'A',N'202','A','2026-09-15'),
  (13,N'A',N'202','B','2026-09-16'),(14,N'A',N'203','A','2026-09-16'),(15,N'A',N'203','B','2026-09-17'),
  (16,N'A',N'204','A','2026-09-17'),(17,N'A',N'301','A','2026-09-18'),(18,N'A',N'302','A','2026-10-01'),
  (21,N'B',N'101','A','2026-09-10'),(22,N'B',N'101','B','2026-09-10'),(23,N'B',N'102','A','2026-09-11'),
  (24,N'B',N'103','A','2026-09-11'),(25,N'B',N'103','B','2026-09-12'),(26,N'B',N'103','C','2026-09-12'),
  (27,N'B',N'104','A','2026-09-13'),(28,N'B',N'104','B','2026-09-13'),(29,N'B',N'201','A','2026-09-14'),
  (30,N'B',N'202','A','2026-09-14'),(31,N'B',N'202','B','2026-09-15'),(32,N'B',N'203','A','2026-09-15'),
  (33,N'B',N'204','A','2026-10-01'),(34,N'B',N'204','B','2026-10-01'),(35,N'C',N'101','A','2026-10-02'),
  (36,N'C',N'102','A','2026-10-02'),(37,N'C',N'201','A','2026-10-03'),(38,N'C',N'202','A','2026-10-03')
) v(OgrenciID, Blok, OdaNo, YatakNo, Tarih)
JOIN Bloklar  b  ON b.BlokAdi = v.Blok
JOIN Odalar   od ON od.BlokID = b.BlokID AND od.OdaNo = v.OdaNo
JOIN Yataklar y  ON y.OdaID   = od.OdaID AND y.YatakNo = v.YatakNo;
GO

-- Bakımdaki oda ve arızalı yatak
UPDATE Odalar SET Durum = N'Bakımda'
WHERE  OdaNo = N'301' AND BlokID = (SELECT BlokID FROM Bloklar WHERE BlokAdi = N'C');

UPDATE y SET Durum = N'Arızalı'
FROM   Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID
WHERE  od.BlokID = 1 AND od.OdaNo = N'302' AND y.YatakNo = 'C';
GO

-- Aylık tahakkuklar (SP ile)
EXEC sp_AylikTahakkukOlustur @Donem = '2026-09';
EXEC sp_AylikTahakkukOlustur @Donem = '2026-10';
EXEC sp_AylikTahakkukOlustur @Donem = '2026-11';
EXEC sp_AylikTahakkukOlustur @Donem = '2026-12';
GO

-- Ödemeler (trigger tahakkuk durumunu günceller)
INSERT INTO Odemeler (TahakkukID, Tutar, OdemeTarihi, OdemeYontemi)
SELECT t.TahakkukID,
       CASE WHEN t.Donem = '2026-11' AND t.OgrenciID IN (15, 17, 32, 33) THEN 3000
            WHEN t.Donem = '2026-12' AND t.OgrenciID IN (13, 14, 31)     THEN 2500
            ELSE t.Tutar END,
       DATEADD(MINUTE, 600 + t.OgrenciID * 7, CAST(DATEADD(DAY, t.OgrenciID % 9, CAST(t.Donem + '-01' AS DATE)) AS DATETIME2)),
       CASE t.OgrenciID % 3 WHEN 0 THEN N'Nakit' WHEN 1 THEN N'Kredi Kartı' ELSE N'Havale/EFT' END
FROM   Tahakkuklar t
WHERE  (t.Donem IN ('2026-09', '2026-10') AND t.OgrenciID NOT IN (16, 34))
   OR  (t.Donem = '2026-11' AND t.OgrenciID NOT IN (16, 34))
   OR  (t.Donem = '2026-12' AND (t.OgrenciID <= 14 OR t.OgrenciID BETWEEN 21 AND 31));

-- Aynı tahakkuka ikinci (kısmi) ödeme örneği
INSERT INTO Odemeler (TahakkukID, Tutar, OdemeTarihi, OdemeYontemi)
SELECT TahakkukID, 1000, '2026-11-25 14:30', N'Nakit' FROM Tahakkuklar WHERE OgrenciID = 17 AND Donem = '2026-11';
GO

-- Personel görevleri
INSERT INTO PersonelGorevleri (PersonelID, BlokID, GorevTanimi, Oncelik, AtamaTarihi, SonTarih, TamamlanmaTarihi, Durum) VALUES
 (8, 1,    N'A blok 104 nolu oda kalorifer peteği tamiri',          N'Yüksek', '2026-11-02', '2026-11-05', '2026-11-04', N'Tamamlandı'),
 (8, 3,    N'C blok 301 nolu oda su kaçağı onarımı',                N'Acil',   '2026-12-10', '2026-12-20', NULL,         N'Devam Ediyor'),
 (9, 2,    N'B blok koridor aydınlatmalarının LED ile değişimi',    N'Normal', '2026-12-01', '2026-12-31', NULL,         N'Atandı'),
 (9, 1,    N'A blok 302-C yatağı karyola onarımı',                  N'Normal', '2026-12-15', '2027-01-10', NULL,         N'Atandı'),
 (6, 1,    N'A blok ortak alan haftalık genel temizlik',            N'Normal', '2026-12-20', '2026-12-22', '2026-12-22', N'Tamamlandı'),
 (7, 2,    N'B blok çamaşırhane dezenfeksiyonu',                    N'Yüksek', '2026-12-18', '2026-12-19', '2026-12-19', N'Tamamlandı'),
 (7, 3,    N'C blok merdiven boşluğu temizliği',                    N'Düşük',  '2026-12-21', '2027-01-05', NULL,         N'Atandı'),
 (4, NULL, N'Yılbaşı gecesi ek güvenlik nöbeti planlaması',         N'Yüksek', '2026-12-20', '2026-12-30', NULL,         N'Devam Ediyor'),
 (5, NULL, N'Kamera kayıt sisteminin aylık kontrolü',               N'Normal', '2026-11-25', '2026-12-05', '2026-12-04', N'Tamamlandı'),
 (3, NULL, N'Kasım dönemi tahsilat raporunun hazırlanması',         N'Normal', '2026-12-01', '2026-12-07', '2026-12-06', N'Tamamlandı'),
 (3, NULL, N'Borçlu öğrencilerin velilerine bilgilendirme yapılması', N'Yüksek', '2026-12-12', '2026-12-18', NULL,     N'Devam Ediyor'),
 (2, NULL, N'Bahar dönemi yerleştirme planının hazırlanması',       N'Normal', '2026-12-15', '2027-01-15', NULL,         N'Atandı'),
 (10, NULL, N'Yemekhane menü planı (Kasım)',                        N'Normal', '2026-10-25', '2026-10-31', '2026-10-30', N'Tamamlandı');
GO

-- İzinler
INSERT INTO Izinler (OgrenciID, IzinTuru, BaslangicTarihi, BitisTarihi, GidilecekAdres, TalepTarihi, Durum, OnaylayanPersonelID) VALUES
 ( 1, N'Hafta Sonu',  '2026-10-17', '2026-10-18', N'Kocaeli / İzmit, aile evi',        '2026-10-14 10:00', N'Onaylandı',  2),
 ( 1, N'Resmi Tatil', '2026-10-28', '2026-10-30', N'Kocaeli / İzmit, aile evi',        '2026-10-20 11:20', N'Onaylandı',  2),
 ( 4, N'Sağlık',      '2026-11-09', '2026-11-12', N'Ankara / Çankaya, Şehir Hastanesi', '2026-11-08 09:15', N'Onaylandı',  1),
 ( 7, N'Hafta Sonu',  '2026-11-21', '2026-11-22', N'Bursa / Nilüfer',                  '2026-11-18 16:40', N'Reddedildi', 2),
 (12, N'Ailevi',      '2026-12-04', '2026-12-08', N'Düzce / Merkez',                   '2026-12-02 13:05', N'Onaylandı',  1),
 (21, N'Hafta Sonu',  '2026-12-12', '2026-12-13', N'İstanbul / Kadıköy',               '2026-12-09 18:30', N'Onaylandı',  2),
 (21, N'Resmi Tatil', '2026-12-31', '2027-01-02', N'İstanbul / Kadıköy',               '2026-12-22 10:10', N'Beklemede',  NULL),
 (24, N'Sağlık',      '2026-12-23', '2026-12-27', N'Sakarya / Serdivan, aile evi',     '2026-12-22 08:45', N'Onaylandı',  1),
 (27, N'Hafta Sonu',  '2026-12-26', '2026-12-27', N'Eskişehir / Tepebaşı',             '2026-12-23 17:00', N'Onaylandı',  2),
 (30, N'Diğer',       '2027-01-03', '2027-01-04', N'Bilecik / Merkez, staj görüşmesi', '2026-12-24 12:00', N'Beklemede',  NULL),
 (33, N'Resmi Tatil', '2026-12-31', '2027-01-01', N'Kocaeli / Gebze',                  '2026-12-24 15:30', N'Beklemede',  NULL),
 ( 5, N'Ailevi',      '2027-01-05', '2027-01-09', N'Trabzon / Ortahisar',              '2026-12-25 09:00', N'Beklemede',  NULL),
 (36, N'Hafta Sonu',  '2026-12-05', '2026-12-06', N'Sakarya / Adapazarı',              '2026-12-03 19:00', N'Reddedildi', 2);
GO

-- Giriş-çıkış hareketleri (22-25 Aralık)
INSERT INTO GirisCikislar (OgrenciID, HareketTipi, HareketZamani, Kapi)
SELECT v.OgrenciID, h.Tip,
       DATEADD(MINUTE, h.Dakika + (v.OgrenciID * 3) % 50, DATEADD(DAY, g.Gun, CAST('2026-12-22' AS DATETIME2(0)))),
       CASE WHEN v.OgrenciID % 5 = 0 THEN N'Arka Kapı' ELSE N'Ana Kapı' END
FROM   vw_AktifYerlesimler v
CROSS JOIN (VALUES (0),(1),(2),(3)) g(Gun)
CROSS JOIN (VALUES (N'Çıkış', 8*60), (N'Giriş', 18*60)) h(Tip, Dakika)
WHERE  v.OgrenciID NOT IN (24, 27, 10, 25);  -- izinli / ayrılacak öğrenciler

-- Bazı öğrenciler 25 Aralık akşamı tekrar çıkmış (şu an dışarıda)
INSERT INTO GirisCikislar (OgrenciID, HareketTipi, HareketZamani, Kapi)
SELECT OgrenciID, N'Çıkış', DATEADD(MINUTE, OgrenciID, CAST('2026-12-25 21:00' AS DATETIME2(0))), N'Ana Kapı'
FROM   vw_AktifYerlesimler WHERE OgrenciID % 4 = 0 AND OgrenciID NOT IN (24, 27, 10, 25);

-- İzinli öğrencilerin izne çıkışı
INSERT INTO GirisCikislar (OgrenciID, HareketTipi, HareketZamani, Kapi) VALUES
 (24, N'Çıkış', '2026-12-23 09:10', N'Ana Kapı'),
 (27, N'Çıkış', '2026-12-25 17:45', N'Otopark Kapısı');
GO

-- Oda değişiklikleri (SP ile, transaction içinde)
DECLARE @Y INT;
SELECT @Y = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID
WHERE od.BlokID = 1 AND od.OdaNo = N'301' AND y.YatakNo = 'B';
EXEC sp_OdaDegistir @OgrenciID = 2, @YeniYatakID = @Y, @Gerekce = N'Oda arkadaşı ile uyumsuzluk', @PersonelID = 2;

SELECT @Y = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID
WHERE od.BlokID = 2 AND od.OdaNo = N'301' AND y.YatakNo = 'A';
EXEC sp_OdaDegistir @OgrenciID = 22, @YeniYatakID = @Y, @Gerekce = N'Daha sessiz kat talebi', @PersonelID = 1;

SELECT @Y = y.YatakID FROM Yataklar y JOIN Odalar od ON od.OdaID = y.OdaID
WHERE od.BlokID = 1 AND od.OdaNo = N'204' AND y.YatakNo = 'B';
EXEC sp_OdaDegistir @OgrenciID = 4, @YeniYatakID = @Y, @Gerekce = N'Ekonomik oda tipine geçiş talebi', @PersonelID = 2;
GO

-- Yurttan ayrılışlar (SP ile; trigger yatağı boşaltır)
EXEC sp_OgrenciAyrilis @OgrenciID = 10, @AyrilisNedeni = N'Mezuniyet',    @Aciklama = N'Erken mezuniyet', @PersonelID = 1, @AyrilisTarihi = '2026-12-20';
EXEC sp_OgrenciAyrilis @OgrenciID = 25, @AyrilisNedeni = N'Kendi İsteği', @Aciklama = N'Ailesinin yanına taşındı', @PersonelID = 2, @AyrilisTarihi = '2026-12-21';
GO

-- Personel pasife alma (INSTEAD OF DELETE trigger)
DELETE FROM Personeller WHERE PersonelID = 10;
GO

-- Yönetici hesabı (şifre SP içinde özetlenir)
EXEC sp_YoneticiEkle @KullaniciAdi = N'admin', @AdSoyad = N'Yurt Müdürü', @Sifre = N'admin123';
GO

PRINT N'04 - Örnek veriler eklendi.';
SELECT N'Universiteler' AS Tablo, COUNT(*) AS KayitSayisi FROM Universiteler UNION ALL
SELECT N'Bloklar', COUNT(*) FROM Bloklar UNION ALL
SELECT N'OdaTipleri', COUNT(*) FROM OdaTipleri UNION ALL
SELECT N'Odalar', COUNT(*) FROM Odalar UNION ALL
SELECT N'Yataklar', COUNT(*) FROM Yataklar UNION ALL
SELECT N'Ogrenciler', COUNT(*) FROM Ogrenciler UNION ALL
SELECT N'Yerlestirmeler', COUNT(*) FROM Yerlestirmeler UNION ALL
SELECT N'OdaDegisiklikleri', COUNT(*) FROM OdaDegisiklikleri UNION ALL
SELECT N'Unvanlar', COUNT(*) FROM Unvanlar UNION ALL
SELECT N'Personeller', COUNT(*) FROM Personeller UNION ALL
SELECT N'PersonelGorevleri', COUNT(*) FROM PersonelGorevleri UNION ALL
SELECT N'Tahakkuklar', COUNT(*) FROM Tahakkuklar UNION ALL
SELECT N'Odemeler', COUNT(*) FROM Odemeler UNION ALL
SELECT N'Izinler', COUNT(*) FROM Izinler UNION ALL
SELECT N'GirisCikislar', COUNT(*) FROM GirisCikislar UNION ALL
SELECT N'Ayrilislar', COUNT(*) FROM Ayrilislar UNION ALL
SELECT N'IslemLoglari', COUNT(*) FROM IslemLoglari UNION ALL
SELECT N'Yoneticiler', COUNT(*) FROM Yoneticiler;
GO
