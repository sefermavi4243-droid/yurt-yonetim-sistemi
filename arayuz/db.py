import re

import pyodbc

SERVER = r"localhost\SQLEXPRESS"
DATABASE = "YurtYonetimDB"


def _driver() -> str:
    drivers = pyodbc.drivers()
    for name in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server", "SQL Server"):
        if name in drivers:
            return name
    raise RuntimeError("SQL Server ODBC sürücüsü bulunamadı.")


def connection_string() -> str:
    return (
        f"DRIVER={{{_driver()}}};SERVER={SERVER};DATABASE={DATABASE};"
        "Trusted_Connection=yes;TrustServerCertificate=yes"
    )


class DBError(Exception):
    """Kullanıcıya gösterilebilir veritabanı hatası."""

    def __init__(self, message, number=None):
        super().__init__(message)
        self.number = number


# Kısıt adlarına göre anlaşılır Türkçe açıklamalar
CONSTRAINT_MESSAGES = {
    "CK_Ogrenciler_TC": "T.C. kimlik numarası 11 haneli olmalı, yalnız rakam içermeli ve 0 ile başlamamalıdır.",
    "CK_Personeller_TC": "T.C. kimlik numarası 11 haneli olmalı, yalnız rakam içermeli ve 0 ile başlamamalıdır.",
    "CK_Ogrenciler_AdSoyad": "Ad ve soyad rakam içeremez.",
    "CK_Ogrenciler_VeliAdSoyad": "Veli adı soyadı rakam içeremez.",
    "CK_Personeller_AdSoyad": "Ad ve soyad rakam içeremez.",
    "CK_Ogrenciler_Telefon": "Telefon numarası 05XXXXXXXXX biçiminde (11 hane) olmalıdır.",
    "CK_Ogrenciler_VeliTelefon": "Veli telefonu 05XXXXXXXXX biçiminde (11 hane) olmalıdır.",
    "CK_Personeller_Telefon": "Telefon numarası 05XXXXXXXXX biçiminde (11 hane) olmalıdır.",
    "CK_Ogrenciler_Eposta": "Geçerli bir e-posta adresi giriniz.",
    "CK_Personeller_Eposta": "Geçerli bir e-posta adresi giriniz.",
    "CK_Ogrenciler_Yas": "Öğrenci en az 16, kayıt tarihinde en fazla 40 yaşında olmalıdır.",
    "CK_Ogrenciler_Sinif": "Sınıf düzeyi 0 (hazırlık) ile 6 arasında olmalıdır.",
    "CK_Odemeler_Tutar": "Ödeme tutarı sıfırdan büyük olmalıdır.",
    "CK_Izinler_Tarih": "İzin bitişi başlangıçtan önce olamaz ve izin en fazla 30 gün olabilir.",
    "CK_Personeller_Maas": "Maaş sıfırdan büyük olmalıdır.",
    "CK_PersonelGorevleri_Tarih": "Son tarih, atama tarihinden önce olamaz.",
    "CK_OdaDegisiklikleri_Gerekce": "Gerekçe en az 5 karakter olmalıdır.",
    "UQ_Ogrenciler_TCKimlikNo": "Bu T.C. kimlik numarası ile kayıtlı öğrenci var.",
    "UQ_Ogrenciler_Eposta": "Bu e-posta adresi başka bir öğrencide kayıtlı.",
    "UQ_Personeller_TC": "Bu T.C. kimlik numarası ile kayıtlı personel var.",
    "UQ_Personeller_Eposta": "Bu e-posta adresi başka bir personelde kayıtlı.",
    "UQ_Odalar_BlokOda": "Bu blokta aynı numaralı oda zaten var.",
    "UX_Yerlestirmeler_AktifYatak": "Seçilen yatak dolu.",
    "UX_Yerlestirmeler_AktifOgrenci": "Öğrencinin zaten aktif bir yerleştirmesi var.",
}

# Kolona sığmayan değer (hata 2628): kolon adına göre açıklama
TRUNCATION_MESSAGES = {
    "TCKimlikNo": "T.C. kimlik numarası 11 haneden uzun olamaz.",
    "VeliTelefon": "Veli telefonu 05XXXXXXXXX biçiminde (11 hane) olmalıdır.",
    "Telefon": "Telefon numarası 05XXXXXXXXX biçiminde (11 hane) olmalıdır.",
}
_TRUNC_RE = re.compile(r"column '(\w+)'")

_MSG_RE = re.compile(r"\[SQL Server\]([^\[]*?)\s*\((\d+)\)\s*(?:\(SQL\w+\))?\s*(?:;|$)")


def translate_error(err: Exception) -> DBError:
    text = str(err.args[1]) if len(err.args) > 1 else str(err)
    matches = _MSG_RE.findall(text)
    if not matches:
        return DBError(text)
    # Anlamlı ilk mesaj ("The statement has been terminated." gibi ekleri atla)
    msg, num = matches[0]
    for m, n in matches:
        if "statement has been terminated" not in m.lower():
            msg, num = m, n
            break
    if num == "2628":
        col = _TRUNC_RE.search(msg)
        if col and col.group(1) in TRUNCATION_MESSAGES:
            return DBError(TRUNCATION_MESSAGES[col.group(1)], 2628)
    for key, friendly in CONSTRAINT_MESSAGES.items():
        if key in msg:
            return DBError(friendly, int(num))
    return DBError(msg.strip(), int(num))


class Database:
    def __init__(self):
        self.conn = pyodbc.connect(connection_string(), autocommit=True, timeout=10)

    def _run(self, sql, params=()):
        cur = self.conn.cursor()
        results, messages = [], []
        try:
            cur.execute(sql, params)
            while True:
                messages.extend(m for _, m in cur.messages)
                if cur.description:
                    cols = [c[0] for c in cur.description]
                    results.append((cols, [tuple(r) for r in cur.fetchall()]))
                if not cur.nextset():
                    break
        except pyodbc.Error as e:
            raise translate_error(e) from None
        finally:
            cur.close()
        return results, messages

    def query(self, sql, params=()):
        """İlk sonuç kümesini (kolonlar, satırlar) döndürür."""
        results, _ = self._run(sql, params)
        return results[0] if results else ([], [])

    def rows(self, sql, params=()):
        return self.query(sql, params)[1]

    def scalar(self, sql, params=()):
        rows = self.rows(sql, params)
        return rows[0][0] if rows else None

    def execute(self, sql, params=()):
        """Tüm sonuç kümelerini ve PRINT mesajlarını döndürür."""
        return self._run(sql, params)

    def proc(self, name, **kwargs):
        """Stored procedure'ü isimli parametrelerle çağırır."""
        names = list(kwargs)
        sql = "SET NOCOUNT ON; EXEC " + name + " " + ", ".join(f"@{n} = ?" for n in names)
        return self._run(sql, [kwargs[n] for n in names])
