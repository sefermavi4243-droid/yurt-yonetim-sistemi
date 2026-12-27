# Yurt Yönetim Sistemi (VTYS Projesi 2026-2027)

Microsoft SQL Server 2022 + Python (PySide6 / Qt) masaüstü arayüzü.

## Klasörler
| Yol | İçerik |
|---|---|
| `sql/01_veritabani_ve_tablolar.sql` | Veritabanı, 17 tablo, 4 görünüm (PK, FK, CHECK, UNIQUE, DEFAULT, NOT NULL) |
| `sql/02_triggerlar.sql` | 23 trigger (INSERT / UPDATE / DELETE, AFTER + INSTEAD OF) |
| `sql/03_stored_procedureler.sql` | 23 stored procedure |
| `sql/04_ornek_veriler.sql` | Örnek veriler |
| `sql/05_sorgular.sql` | 16 sorgu (her birinin ihtiyacı ve yapıları açıklamalı) |
| `sql/06_transactionlar.sql` | 4 transaction senaryosu (COMMIT, ROLLBACK, SAVE TRANSACTION) |
| `sql/07_test_senaryolari.sql` | 42 test (14 başarılı + 28 hatalı işlem) |
| `docs/Proje_Raporu.docx` / `.pdf` | Proje raporu |
| `docs/ER_Diyagrami.png` / `.pdf` | ER diyagramı |
| `docs/Test_Sonuclari.txt`, `docs/Cikti_*.txt` | Çalıştırma çıktıları |
| `arayuz/` | Kullanıcı arayüzü (`main.py`, `ui/`, `db.py`) |
| `tools/` | Kurulum, ER diyagramı ve rapor üretme betikleri |

## Kurulum
1. SQL Server (Express) ve **ODBC Driver 18 for SQL Server** kurulu olmalı. Sunucu: `localhost\SQLEXPRESS`
   (farklıysa `arayuz/db.py` ve `tools/run_sql.py` içindeki `SERVER` değerini değiştirin).
2. Veritabanını kurun: `KURULUM.bat` **veya** SSMS'te `sql/01` ... `07` dosyalarını sırayla çalıştırın.
3. Arayüzü açın: `ARAYUZ.bat` (veya `pip install -r arayuz/requirements.txt` ve `python arayuz/main.py`).

## Yeniden üretme
- ER diyagramı: `python tools/er_diyagrami.py`
- Ekran görüntüleri: `python arayuz/main.py --screenshots docs/ekran_goruntuleri`
- Rapor: `python tools/rapor_olustur.py` (geçici `YurtYonetimDB_Test` veritabanında testleri çalıştırır; asıl veritabanına dokunmaz; kısa rapor, ~7 sayfa)
