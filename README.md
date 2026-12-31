# Yurt Yönetim Sistemi

Veritabanı Yönetim Sistemleri dönem projesi.
Sefer Mavi - 240710095

Veritabanı: Microsoft SQL Server 2022 Express
Arayüz: Python (PySide6)

![Gösterge paneli](docs/gorseller/gosterge_paneli.png)

## ER Diyagramı
![ER diyagramı](docs/ER_Diyagrami.png)

## Arayüz
| Öğrenciler | Odalar ve yataklar |
|---|---|
| ![Öğrenciler](docs/gorseller/ogrenciler.png) | ![Odalar ve yataklar](docs/gorseller/odalar.png) |

| Ücret ve ödemeler | Raporlar (SQL sorguları) |
|---|---|
| ![Ücret ve ödemeler](docs/gorseller/odemeler.png) | ![Raporlar](docs/gorseller/raporlar.png) |

## Dosyalar
- `docs/ER_Diyagrami.png` (ve `.pdf`): ER diyagramı
- `rapor örnek.pdf`: örnek rapor
- `sql/01_veritabani_ve_tablolar.sql`: veritabanı ve tablo oluşturma
- `sql/02_triggerlar.sql`: trigger'lar
- `sql/03_stored_procedureler.sql`: stored procedure'ler
- `sql/04_ornek_veriler.sql`: örnek veriler
- `sql/05_sorgular.sql`: SQL sorguları
- `sql/06_transactionlar.sql`: transaction senaryoları
- `sql/07_test_senaryolari.sql`: test senaryoları
- `docs/Test_Sonuclari.txt`, `docs/Cikti_05_Sorgular.txt`, `docs/Cikti_06_Transactionlar.txt`: çalıştırma sonuçları
- `arayuz/`: kullanıcı arayüzü
- `tools/kurulum.py`: SQL dosyalarını sırayla çalıştırıp çıktı dosyalarını üretir
- `tools/run_sql.py`: `GO` ile ayrılmış SQL dosyalarını çalıştıran yardımcı modül

## Çalıştırma
1. SQL Server Express ve ODBC Driver 18 for SQL Server kurulu olmalı. Sunucu adı `localhost\SQLEXPRESS`
   değilse `arayuz/db.py` ve `tools/run_sql.py` içindeki `SERVER` değeri değiştirilmeli.
2. SSMS'te `sql` klasöründeki dosyalar 01'den 07'ye sırayla çalıştırılır. Ya da `KURULUM.bat` çalıştırılır.
3. Arayüz için `ARAYUZ.bat` çalıştırılır (veya `pip install -r arayuz/requirements.txt` ve `python arayuz/main.py`).
4. Giriş ekranında iki seçenek var:
   - Yönetici: kullanıcı adı `admin`, şifre `admin123`. Bütün sayfalar açılır.
   - Öğrenci: T.C. kimlik no ve doğum tarihi (örnek: `10234567801`, `12.04.2005`). Öğrenci yalnızca kendi
     bilgilerini, borçlarını, izinlerini ve giriş-çıkış geçmişini görür, kendi adına izin talebi verebilir.

## Gereksinimler
- Python 3.10 veya üstü
- `PySide6>=6.6`, `pyodbc>=5.0` (bkz. `arayuz/requirements.txt`)
- Microsoft SQL Server 2022 Express
- ODBC Driver 18 for SQL Server (17 veya eski `SQL Server` sürücüsü de denenir)

## Sorun Giderme
- `Data source name not found` hatası: ODBC Driver 18 for SQL Server kurulu değildir.
- `Login failed` veya bağlantı zaman aşımı: SQL Server servisinin çalıştığı ve `SERVER` değerinin doğru olduğu kontrol edilmeli.
- `python` komutu bulunamıyor: Python kurulumunda "Add python.exe to PATH" seçeneği işaretlenmeli.
